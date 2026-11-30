# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class OdooTimesheetSyncJob < ApplicationJob
  retry_on OdooIntegration::Client::Error, wait: :polynomially_longer, attempts: 5

  def perform(action, id)
    return if !OdooIntegration::Timesheet.enabled?

    timesheet = OdooIntegration::Timesheet.new

    case action
    when 'push'
      entry = Ticket::TimeAccounting.find_by(id: id)
      return if entry.nil?

      result = timesheet.push(entry)
      Rails.logger.info "Odoo timesheet for time accounting #{id}: #{result}"
    when 'remove'
      timesheet.remove(id)
    when 'ticket'
      ticket = Ticket.find_by(id: id)
      timesheet.sync_ticket(ticket) if ticket
    end
  end
end
