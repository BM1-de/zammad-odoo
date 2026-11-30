# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class OdooIntegrationUpdateCheck < ActiveRecord::Migration[7.1]
  def self.up
    new.migrate(:up)
  end

  def self.down
    new.migrate(:down)
  end

  def up
    return if !Setting.exists?(name: 'system_init_done')

    UserInfo.ensure_current_user_id do
      Setting.create_if_not_exists(
        title:       'Odoo integration update check',
        name:        'odoo_integration_update_check',
        area:        'Integration::Odoo',
        description: 'Looks once a day on GitHub for a newer release of the Odoo integration.',
        options:     {},
        state:       true,
        preferences: { permission: ['admin.package'] },
        frontend:    false,
      )
      Setting.create_if_not_exists(
        title:       'Odoo integration latest release',
        name:        'odoo_integration_latest_release',
        area:        'Integration::Odoo',
        description: 'Latest release found by the update check.',
        options:     {},
        state:       {},
        preferences: { permission: ['admin.package'] },
        frontend:    false,
      )
      Scheduler.create_if_not_exists(
        name:     'Check for a newer release of the Odoo integration.',
        method:   'OdooIntegration::UpdateCheck.run',
        period:   1.day,
        prio:     2,
        active:   true,
        # Due in an hour: Zammad is restarted after the installation by then.
        last_run: 23.hours.ago,
      )
    end
  end

  def down
    Scheduler.where(method: 'OdooIntegration::UpdateCheck.run').destroy_all
    Setting.find_by(name: 'odoo_integration_update_check')&.destroy
    Setting.find_by(name: 'odoo_integration_latest_release')&.destroy
  end
end
