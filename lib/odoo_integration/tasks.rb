# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # Creates an Odoo task (project.task) from a ticket and links it back.
  class Tasks
    DESCRIPTION_LIMIT = 4000

    def initialize(client: Client.from_settings, lang: nil)
      @client = client
      @lang   = lang
    end

    attr_reader :client

    def create(ticket:, project_id:, name:, agent:, description: nil)
      values = {
        'name'        => name.presence || ticket.title,
        'project_id'  => project_id.to_i,
        'description' => description_html(ticket, description),
      }

      partner = Contacts.new(client: client, lang: @lang).partner_for_user(ticket.customer)
      values['partner_id'] = partner['id'] if partner

      odoo_user = odoo_user_for(agent)
      values['user_ids'] = [[6, 0, [odoo_user]]] if odoo_user

      task_id = client.create('project.task', values, context: @lang ? { lang: @lang } : {})

      OdooReference.create!(ticket: ticket, odoo_model: 'project.task', odoo_id: task_id, created_by_id: agent&.id)
      task_id
    end

    # Active projects for the task dialog. customer_only restricts them to the
    # customer's company and its contacts; otherwise the customer's come first.
    def projects(partner_id: nil, query: nil, customer_only: false, limit: 50)
      domain = [['active', '=', true]]
      domain << ['display_name', 'ilike', query.to_s.strip] if query.present?
      domain << ['partner_id', 'child_of', commercial_ids(partner_id)] if customer_only && partner_id.present?

      rows = client.search_read('project.project', domain: domain, fields: %w[id display_name partner_id], limit: limit, order: 'write_date desc', context: @lang ? { lang: @lang } : {})
      return rows if partner_id.blank? || customer_only

      own, other = rows.partition { |row| row['partner_id'].is_a?(Array) && commercial_ids(partner_id).include?(row['partner_id'][0]) }
      own + other
    end

    private

    def commercial_ids(partner_id)
      @commercial_ids ||= begin
        partner = client.read('res.partner', [partner_id], fields: %w[id commercial_partner_id]).first
        [partner_id.to_i, partner&.dig('commercial_partner_id', 0)].compact
      end
    end

    def odoo_user_for(agent)
      return nil if agent.nil? || agent.email.blank?

      client.search_read('res.users', domain: [['login', '=ilike', agent.email.strip]], fields: ['id'], limit: 1).first&.dig('id')
    end

    def description_html(ticket, description)
      text = description.presence || first_article_text(ticket)
      link = %(<p><a href="#{ERB::Util.html_escape(OdooIntegration.ticket_url(ticket))}">#{ERB::Util.html_escape(OdooIntegration.ticket_label(ticket))}</a></p>)
      return link if text.blank?

      paragraphs = text.to_s.truncate(DESCRIPTION_LIMIT).split(%r{\n{2,}}).map do |paragraph|
        "<p>#{ERB::Util.html_escape(paragraph).gsub("\n", '<br>')}</p>"
      end
      link + paragraphs.join
    end

    def first_article_text(ticket)
      article = ticket.articles.where(internal: false).first || ticket.articles.first
      return nil if article.nil?

      article.content_type == 'text/html' ? article.body.html2text : article.body
    end
  end
end
