# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # Finds the Odoo contact (res.partner) behind a Zammad user or organization.
  #
  # Users are matched by email address, organizations through the company of a
  # matched member or by exact company name. Every match is remembered in
  # ExternalSync, so the next lookup is a single read and a contact renamed in
  # Odoo stays linked. ExternalSync allows each source_id only once per source,
  # hence one source per Zammad object type.
  class Contacts
    PARTNER_FIELDS = %w[display_name name email phone mobile function is_company parent_id commercial_partner_id website street zip city].freeze

    def initialize(client: Client.from_settings, lang: nil)
      @client = client
      @lang   = lang
    end

    attr_reader :client

    def partner_for_user(user)
      return nil if user.nil? || user.id == 1

      mapped = mapped_partner('User', user.id)
      return mapped if mapped
      return nil if user.email.blank?

      partner = client.search_read(
        'res.partner',
        domain:  [['email', '=ilike', user.email.strip]],
        fields:  partner_fields,
        limit:   1,
        order:   'is_company asc, id asc',
        context: context,
      ).first
      remember('User', user.id, partner)
      partner
    end

    def partner_for_organization(organization, member_partner: nil)
      return nil if organization.nil?

      mapped = mapped_partner('Organization', organization.id)
      return mapped if mapped

      partner = company_of(member_partner) || company_by_name(organization.name)
      remember('Organization', organization.id, partner)
      partner
    end

    def read_partner(id)
      client.read('res.partner', [id], fields: partner_fields, context: context).first
    end

    def serialize(partner)
      return nil if partner.nil?

      {
        id:      partner['id'],
        name:    partner['display_name'] || partner['name'],
        company: partner['parent_id'].is_a?(Array) ? partner['parent_id'][1] : nil,
        email:   partner['email'].presence,
        phone:   partner['phone'].presence,
        mobile:  partner['mobile'].presence,
        function: partner['function'].presence,
        city:    [partner['zip'], partner['city']].compact_blank.join(' ').presence,
        url:     client.record_url('res.partner', partner['id']),
      }
    end

    def self.source(object)
      "Odoo::#{object}"
    end

    def self.mapping(object, o_id)
      ExternalSync.find_by(source: source(object), object: object, o_id: o_id)
    end

    def self.mapped_o_id(object, partner_id)
      ExternalSync.find_by(source: source(object), object: object, source_id: partner_id.to_s)&.o_id
    end

    def self.forget(object, o_id)
      ExternalSync.where(source: source(object), object: object, o_id: o_id).destroy_all
    end

    def self.remember(object, o_id, partner_id)
      return if partner_id.blank?

      ExternalSync.transaction do
        forget(object, o_id)
        ExternalSync.where(source: source(object), source_id: partner_id.to_s).destroy_all
        ExternalSync.create!(source: source(object), source_id: partner_id.to_s, object: object, o_id: o_id)
      end
    end

    def remember(object, o_id, partner)
      return if partner.nil?

      self.class.remember(object, o_id, partner['id'])
    end

    def partner_fields
      @partner_fields ||= begin
        known = client.fields_get('res.partner', lang: @lang)
        PARTNER_FIELDS.select { |field| known.key?(field) }
      end
    end

    def company_of(partner)
      return nil if partner.nil?

      commercial = partner['commercial_partner_id']
      return nil if !commercial.is_a?(Array) || commercial[0] == partner['id'] && !partner['is_company']

      read_partner(commercial[0])
    end

    private

    def context
      @lang ? { lang: @lang } : {}
    end

    def mapped_partner(object, o_id)
      sync = self.class.mapping(object, o_id)
      return nil if sync.nil?

      partner = read_partner(sync.source_id.to_i)

      # Contact deleted or archived in Odoo: drop the mapping and match again.
      sync.destroy if partner.nil?
      partner
    end


    def company_by_name(name)
      return nil if name.blank?

      client.search_read(
        'res.partner',
        domain:  [['is_company', '=', true], ['name', '=ilike', name.strip]],
        fields:  partner_fields,
        limit:   1,
        context: context,
      ).first
    end
  end
end
