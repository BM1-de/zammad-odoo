# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # The Odoo record types a ticket can be linked to, and how they are shown.
  #
  # Field labels and selection values are taken from Odoo itself (fields_get in
  # the agent's language), so the sidebar speaks the same words as Odoo.
  class Records
    TYPES = {
      'project.project' => {
        label:   'Project',
        module:  'project',
        fields:  %w[partner_id user_id stage_id last_update_status date_start date],
        partner: 'partner_id',
      },
      'project.task'    => {
        label:   'Task',
        module:  'project',
        fields:  %w[project_id partner_id stage_id state user_ids date_deadline allocated_hours effective_hours],
        partner: 'partner_id',
      },
      'sale.order'      => {
        label:   'Quotation / Order',
        module:  'sale',
        fields:  %w[partner_id state amount_total user_id date_order validity_date],
        partner: 'partner_id',
      },
      'account.move'    => {
        label:   'Invoice',
        module:  'account',
        fields:  %w[partner_id state payment_state amount_total amount_residual invoice_date invoice_date_due],
        partner: 'partner_id',
        domain:  [['move_type', 'in', %w[out_invoice out_refund]]],
      },
    }.freeze

    MONEY_FIELDS = %w[amount_total amount_residual].freeze
    HOUR_FIELDS  = %w[allocated_hours effective_hours].freeze

    def self.models
      TYPES.keys
    end

    def self.valid_model?(model)
      TYPES.key?(model.to_s)
    end

    # Accepts the URLs Odoo shows in the browser:
    #   https://odoo.example.com/odoo/project.task/42
    #   https://odoo.example.com/odoo/action-123/42?…    (model unknown → nil)
    #   https://odoo.example.com/odoo/project/5/tasks/42  (task 42)
    #   https://odoo.example.com/web#id=42&model=project.task&view_type=form
    def self.parse_url(url)
      uri = URI.parse(url.to_s.strip)
      return nil if uri.path.blank? && uri.fragment.blank?

      if uri.fragment.present? && uri.fragment.include?('model=')
        params = Rack::Utils.parse_query(uri.fragment)
        return [params['model'], params['id'].to_i] if valid_model?(params['model']) && params['id'].to_i.positive?
      end

      segments = uri.path.to_s.split('/').compact_blank
      return nil if segments.first != 'odoo'

      segments.drop(1).each_cons(2).reverse_each do |name, id|
        next if !id.match?(%r{\A\d+\z})

        model = PATH_ALIASES[name] || name
        return [model, id.to_i] if valid_model?(model)
      end

      nil
    rescue URI::InvalidURIError
      nil
    end

    PATH_ALIASES = {
      'project'   => 'project.project',
      'tasks'     => 'project.task',
      'action-project.action_view_all_task' => 'project.task',
      'sales'     => 'sale.order',
      'orders'    => 'sale.order',
      'quotations' => 'sale.order',
      'invoicing' => 'account.move',
      'customer-invoices' => 'account.move',
    }.freeze

    def initialize(client: Client.from_settings, lang: nil)
      @client = client
      @lang   = lang
    end

    attr_reader :client

    # Models whose Odoo app is installed. Cached for an hour per endpoint.
    def available_models
      key = ['odoo_integration', 'available_models', client.endpoint, client.database].join(':')
      Rails.cache.fetch(key, expires_in: 1.hour) do
        TYPES.keys.select { |model| client.model_available?(model) }
      end
    end

    def find(references)
      references.group_by(&:first).flat_map do |model, pairs|
        fetch(model, pairs.map(&:last))
      end
    end

    def fetch(model, ids)
      return [] if ids.blank? || !self.class.valid_model?(model)

      records = client.read(model, ids, fields: read_fields(model), context: context)
      serialize(model, records)
    end

    def search(model, query:, partner_id: nil, limit: 20)
      return [] if !self.class.valid_model?(model)

      domain = (TYPES[model][:domain] || []).dup
      if query.present?
        domain << '|' << ['id', '=', query.to_i] if query.to_s.match?(%r{\A\d+\z})
        domain << ['display_name', 'ilike', query.to_s]
      end
      domain << [TYPES[model][:partner], 'child_of', partner_id.to_i] if partner_id.present?

      records = client.search_read(model, domain: domain, fields: read_fields(model), limit: limit, order: 'write_date desc', context: context)
      serialize(model, records)
    end

    private

    def context
      @lang ? { lang: @lang } : {}
    end

    def definitions(model)
      @definitions ||= {}
      @definitions[model] ||= client.fields_get(model, lang: @lang)
    end

    def read_fields(model)
      ['display_name', 'currency_id', *TYPES[model][:fields]].select { |field| definitions(model).key?(field) }
    end

    def serialize(model, records)
      relation_names = many2many_names(model, records)

      records.map do |record|
        {
          model:      model,
          id:         record['id'],
          title:      record['display_name'],
          type:       TYPES[model][:label],
          url:        client.record_url(model, record['id']),
          partner_id: many2one_id(record[TYPES[model][:partner]]),
          attributes: attributes(model, record, relation_names),
        }
      end
    end

    def attributes(model, record, relation_names)
      TYPES[model][:fields].filter_map do |field|
        definition = definitions(model)[field]
        next if definition.nil?

        value = format_value(field, definition, record[field], record, relation_names)
        next if value.blank?

        { name: field, label: definition['string'], value: value }
      end
    end

    def format_value(field, definition, value, record, relation_names)
      return nil if value.nil? || value == false || value == []

      case definition['type']
      when 'many2one'
        value.is_a?(Array) ? value[1] : value.to_s
      when 'many2many', 'one2many'
        Array(value).filter_map { |id| relation_names.dig(definition['relation'], id) }.join(', ')
      when 'selection'
        Array(definition['selection']).to_h[value] || value.to_s
      when 'date'
        format_date(value)
      when 'datetime'
        format_date(value.to_s.split.first)
      when 'monetary', 'float'
        return nil if HOUR_FIELDS.include?(field) && value.to_f.zero?

        format_number(field, value, record)
      else
        value.to_s
      end
    end

    def format_number(field, value, record)
      if MONEY_FIELDS.include?(field)
        currency = record['currency_id'].is_a?(Array) ? record['currency_id'][1] : ''
        "#{number(value, 2)} #{currency}".strip
      elsif HOUR_FIELDS.include?(field)
        "#{number(value, 2)} h"
      else
        number(value, 2)
      end
    end

    def german?
      @lang.to_s.start_with?('de')
    end

    def number(value, precision)
      formatted = format("%.#{precision}f", value.to_f)
      integer, fraction = formatted.split('.')
      integer = integer.reverse.scan(%r{\d{1,3}}).join(german? ? '.' : ',').reverse.prepend(value.to_f.negative? ? '-' : '')
      [integer, fraction].compact.join(german? ? ',' : '.')
    end

    def format_date(value)
      date = Date.parse(value.to_s)
      german? ? date.strftime('%d.%m.%Y') : date.iso8601
    rescue ArgumentError
      value.to_s
    end

    def many2many_names(model, records)
      TYPES[model][:fields].each_with_object({}) do |field, names|
        definition = definitions(model)[field]
        next if definition.nil? || %w[many2many one2many].exclude?(definition['type'])

        ids = records.flat_map { |record| Array(record[field]) }.uniq
        next if ids.empty?

        names[definition['relation']] ||= {}
        client.read(definition['relation'], ids, fields: ['display_name'], context: context).each do |row|
          names[definition['relation']][row['id']] = row['display_name']
        end
      end
    end

    def many2one_id(value)
      value.is_a?(Array) ? value[0] : nil
    end
  end
end
