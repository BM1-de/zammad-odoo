# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # Odoo is the leading system for contact data. The hourly run
  #   1. matches Zammad users without a mapping to Odoo contacts by email,
  #   2. copies phone and mobile from Odoo into matched users,
  #   3. assigns users without organization to the organization of their
  #      Odoo company, if that organization is mapped (or may be created),
  #   4. optionally creates Zammad organizations for Odoo customer companies.
  #
  # It never empties a Zammad field and never changes names or email
  # addresses: those are what agents and customers recognise each other by.
  class ContactSync
    BATCH = 200

    def self.run
      return if !enabled?

      UserInfo.ensure_current_user_id { new.run }
    rescue Client::Error => e
      Rails.logger.error "Odoo contact sync failed: #{e.message}"
    end

    def self.enabled?
      OdooIntegration.enabled? && ActiveModel::Type::Boolean.new.cast(OdooIntegration.config[:contact_sync]) == true
    end

    def self.create_organizations?
      ActiveModel::Type::Boolean.new.cast(OdooIntegration.config[:contact_sync_orgs]) == true
    end

    def initialize(client: Client.from_settings)
      @client   = client
      @contacts = Contacts.new(client: client)
      @stats    = Hash.new(0)
    end

    attr_reader :stats

    def run
      match_unmapped_users
      sync_organizations if self.class.create_organizations?
      update_mapped_users
      Rails.logger.info "Odoo contact sync: #{stats.inspect}"
      stats
    end

    private

    attr_reader :client, :contacts

    def match_unmapped_users
      mapped = ExternalSync.where(source: Contacts.source('User'), object: 'User').pluck(:o_id)

      User.where(active: true).where.not(email: [nil, '']).where.not(id: [1, *mapped]).find_in_batches(batch_size: BATCH) do |users|
        by_email = users.index_by { |user| user.email.downcase.strip }
        partners = client.search_read('res.partner', domain: email_domain(by_email.keys), fields: %w[id email is_company], order: 'is_company asc, id asc')

        partners.each do |partner|
          user = by_email.delete(partner['email'].to_s.downcase.strip)
          next if user.nil?

          Contacts.remember('User', user.id, partner['id'])
          stats[:users_matched] += 1
        end
      end
    end

    # Odoo stores email addresses as typed, so the match is case-insensitive:
    # ['|', '|', [email =ilike a], [email =ilike b], [email =ilike c]]
    def email_domain(emails)
      return [['id', '=', 0]] if emails.empty?

      conditions = emails.map { |email| ['email', '=ilike', email] }
      (['|'] * (conditions.size - 1)) + conditions
    end

    def update_mapped_users
      ExternalSync.where(source: Contacts.source('User'), object: 'User').find_in_batches(batch_size: BATCH) do |syncs|
        partners = client.read('res.partner', syncs.map { |sync| sync.source_id.to_i }, fields: contacts.partner_fields).index_by { |partner| partner['id'] }

        syncs.each do |sync|
          partner = partners[sync.source_id.to_i]
          user    = User.find_by(id: sync.o_id)
          next if partner.nil? || user.nil?

          update_user(user, partner)
        end
      end
    end

    def update_user(user, partner)
      changes = {}
      changes[:phone]  = partner['phone']  if partner['phone'].present?  && user.phone != partner['phone']
      changes[:mobile] = partner['mobile'] if partner['mobile'].present? && user.mobile != partner['mobile']

      organization_id = organization_for(partner)
      changes[:organization_id] = organization_id if organization_id && user.organization_id.nil?

      return if changes.empty?

      user.update!(changes)
      stats[:users_updated] += 1
    rescue ActiveRecord::RecordInvalid, Exceptions::UnprocessableEntity => e
      stats[:users_failed] += 1
      Rails.logger.warn "Odoo contact sync: user #{user.id} not updated: #{e.message}"
    end

    def organization_for(partner)
      commercial = partner['commercial_partner_id']
      return nil if !commercial.is_a?(Array) || commercial[0] == partner['id']

      Contacts.mapped_o_id('Organization', commercial[0])
    end

    def sync_organizations
      domain = [['is_company', '=', true]]
      # customer_rank comes with Invoicing/Sales; without it every company counts.
      domain << ['customer_rank', '>', 0] if client.fields_get('res.partner').key?('customer_rank')

      companies = client.search_read('res.partner', domain: domain, fields: %w[id name])

      companies.each do |company|
        next if Contacts.mapped_o_id('Organization', company['id'])

        organization = Organization.find_by(name: company['name']) || create_organization(company)
        next if organization.nil?

        Contacts.remember('Organization', organization.id, company['id'])
        stats[:organizations_mapped] += 1
      end
    end

    def create_organization(company)
      organization = Organization.create!(name: company['name'], note: "Odoo: #{client.record_url('res.partner', company['id'])}")
      stats[:organizations_created] += 1
      organization
    rescue ActiveRecord::RecordInvalid, Exceptions::UnprocessableEntity => e
      Rails.logger.warn "Odoo contact sync: organization #{company['name']} not created: #{e.message}"
      nil
    end
  end
end
