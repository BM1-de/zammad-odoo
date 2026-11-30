# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Connects Zammad with Odoo: links tickets to Odoo records, shows the Odoo
# contact of a customer, creates Odoo tasks from tickets, books accounted time
# as Odoo timesheets and keeps contact data in step with Odoo.
module OdooIntegration
  def self.enabled?
    Setting.get('odoo_integration') == true
  end

  def self.config
    (Setting.get('odoo_config') || {}).with_indifferent_access
  end

  # Zammad locale (de-de) → Odoo language code (de_DE).
  def self.odoo_lang(user = nil)
    locale = user&.locale.presence || Setting.get('locale_default').presence || 'en-us'
    language, region = locale.split('-')
    region.present? ? "#{language}_#{region.upcase}" : language
  end

  def self.ticket_url(ticket)
    "#{Setting.get('http_type')}://#{Setting.get('fqdn')}/#ticket/zoom/#{ticket.id}"
  end

  def self.ticket_label(ticket)
    "#{Setting.get('ticket_hook')}#{ticket.number} #{ticket.title}"
  end

  # 1.5 → "1,50 h" for German, "1.50 h" otherwise.
  def self.format_hours(value, lang)
    formatted = format('%.2f', value.to_f)
    formatted = formatted.tr('.', ',') if lang.to_s.start_with?('de')
    "#{formatted} h"
  end

  # "2026-11-30" → "30.11.2026" for German, unchanged otherwise.
  def self.format_date(value, lang)
    return nil if value.blank?
    return value.to_s if !lang.to_s.start_with?('de')

    Date.parse(value.to_s).strftime('%d.%m.%Y')
  rescue ArgumentError
    value.to_s
  end
end
