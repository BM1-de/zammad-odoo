# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# 0.1.0 created its schedulers due at once: they ran while the old processes
# still lacked the code, failed and were switched off. Switch them on again.
class OdooIntegrationReactivateSchedulers < ActiveRecord::Migration[7.1]
  def self.up
    new.migrate(:up)
  end

  def self.down
    new.migrate(:down)
  end

  def up
    return if !Setting.exists?(name: 'system_init_done')

    Scheduler.where(method: %w[OdooIntegration::ContactSync.run OdooIntegration::Timesheet.retry_pending]).find_each do |scheduler|
      scheduler.update_columns(active: true, status: nil, error_message: nil, last_run: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def down; end
end
