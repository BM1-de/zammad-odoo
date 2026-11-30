# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  module TimeAccountingHook
    extend ActiveSupport::Concern

    included do
      after_commit :odoo_timesheet_push,   on: %i[create update]
      before_destroy :odoo_timesheet_remember_line
      after_commit :odoo_timesheet_remove, on: :destroy
    end

    private

    def odoo_timesheet_push
      return if !OdooIntegration::Timesheet.enabled?
      return if created_by_id == 1

      OdooTimesheetSyncJob.perform_later('push', id)
    end

    # The mapping row is looked up before the entry disappears; the Odoo line
    # id is all the job needs afterwards.
    def odoo_timesheet_remember_line
      @odoo_timesheet_line_id = OdooIntegration::Timesheet.line_id(id)
      # Removed together with its ticket (deleted ticket, spam): the hours were
      # still worked, so the Odoo line stays.
      @odoo_timesheet_keep_line = destroyed_by_association.present?
    end

    def odoo_timesheet_remove
      return if @odoo_timesheet_line_id.nil?

      ExternalSync.where(source: OdooIntegration::Timesheet.source, object: OdooIntegration::Timesheet::OBJECT, o_id: id).destroy_all
      return if @odoo_timesheet_keep_line
      return if !OdooIntegration::Timesheet.enabled?

      OdooTimesheetSyncJob.perform_later('remove', @odoo_timesheet_line_id)
    end
  end
end
