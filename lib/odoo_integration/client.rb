# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # Thin wrapper around Odoo's JSON-2 API (Odoo 19+):
  #   POST <endpoint>/json/2/<model>/<method>
  #   Authorization: bearer <api key>, X-Odoo-Database: <db>
  # The body carries the method's keyword arguments, the response body is the
  # method's return value.
  class Client
    class Error < StandardError; end

    attr_reader :endpoint, :database

    def self.from_settings
      config = Setting.get('odoo_config') || {}
      new(
        endpoint:   config['endpoint'],
        database:   config['database'],
        api_key:    config['api_key'],
        verify_ssl: config.fetch('verify_ssl', true),
        web_url:    config['web_url'],
      )
    end

    # web_url: where agents open Odoo in the browser, if Zammad reaches Odoo
    # under a different (internal) address.
    def initialize(endpoint:, api_key:, database: nil, verify_ssl: true, web_url: nil)
      raise Error, __("The required field 'endpoint' is missing from the config.") if endpoint.blank?
      raise Error, __("The required field 'api_key' is missing from the config.") if api_key.blank?

      @endpoint   = endpoint.to_s.strip.delete_suffix('/')
      @database   = database.presence
      @api_key    = api_key
      @verify_ssl = ActiveModel::Type::Boolean.new.cast(verify_ssl) != false
      @web_url    = web_url.to_s.strip.delete_suffix('/').presence || @endpoint
    end

    def call(model, method, **kwargs)
      headers = { 'Authorization' => "bearer #{@api_key}" }
      headers['X-Odoo-Database'] = @database if @database

      result = UserAgent.post(
        "#{endpoint}/json/2/#{model}/#{method}",
        kwargs,
        {
          json:          true,
          headers:       headers,
          verify_ssl:    @verify_ssl,
          open_timeout:  10,
          read_timeout:  30,
          total_timeout: 45,
          log:           { facility: 'odoo', log_only_on_error: true },
        },
      )

      raise Error, error_message(result) if !result.success?

      result.data
    end

    def search_read(model, domain: [], fields: [], limit: nil, order: nil, context: {})
      args = { domain: domain, fields: fields, context: context }
      args[:limit] = limit if limit
      args[:order] = order if order
      call(model, 'search_read', **args)
    end

    def read(model, ids, fields: [], context: {})
      return [] if ids.blank?

      call(model, 'read', ids: Array(ids).map(&:to_i), fields: fields, context: context)
    end

    def create(model, values, context: {})
      Array(call(model, 'create', vals_list: [values], context: context)).first
    end

    def write(model, ids, values, context: {})
      call(model, 'write', ids: Array(ids).map(&:to_i), vals: values, context: context)
    end

    def unlink(model, ids)
      call(model, 'unlink', ids: Array(ids).map(&:to_i))
    end

    # Field definitions are stable, so they are cached per endpoint, database
    # and language for an hour instead of being fetched on every request.
    def fields_get(model, lang: nil)
      key = ['odoo_integration', 'fields_get', endpoint, database, model, lang].join(':')
      Rails.cache.fetch(key, expires_in: 1.hour) do
        context = lang ? { lang: lang } : {}
        call(model, 'fields_get', attributes: %w[string type selection relation], context: context)
      end
    end

    # Asks the model itself: ir.model is only readable for administrators, and
    # the API user needs no such rights. Missing app and missing access both
    # mean "not available".
    def model_available?(model)
      call(model, 'search_count', domain: [['id', '=', 0]])
      true
    rescue Error
      false
    end

    # Odoo forwards /web# to the record. Links into /odoo/… can fail to open a
    # new tab from another site, because Odoo claims that path as its web app.
    def record_url(model, id)
      "#{@web_url}/web#model=#{model}&id=#{id}&view_type=form"
    end

    def web_url
      @web_url
    end

    private

    def error_message(result)
      data = begin
        JSON.parse(result.body.to_s)
      rescue JSON::ParserError
        nil
      end

      detail = data.is_a?(Hash) ? (data['message'] || data['name']) : nil
      detail ||= result.error.to_s.truncate(300)

      "Odoo (#{result.code || 'no response'}): #{detail}"
    end
  end
end
