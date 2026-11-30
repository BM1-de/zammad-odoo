# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class OdooIntegrationSetup < ActiveRecord::Migration[7.1]
  # Zammad runs package migrations as `ClassName.up` / `.down`
  # (app/models/package/migration.rb); ActiveRecord only has instance methods.
  def self.up
    new.migrate(:up)
  end

  def self.down
    new.migrate(:down)
  end

  def up
    return if !Setting.exists?(name: 'system_init_done')

    UserInfo.ensure_current_user_id do
      create_references_table
      create_settings
      create_scheduler
    end
  end

  def down
    Scheduler.where(method: %w[OdooIntegration::ContactSync.run OdooIntegration::Timesheet.retry_pending]).destroy_all
    Setting.find_by(name: 'odoo_integration')&.destroy
    Setting.find_by(name: 'odoo_config')&.destroy
    drop_table :odoo_references if table_exists?(:odoo_references)
  end

  private

  def create_references_table
    return if table_exists?(:odoo_references)

    create_table :odoo_references do |t|
      t.references :ticket, null: false, foreign_key: { to_table: :tickets, on_delete: :cascade }
      t.string     :odoo_model, limit: 100, null: false
      t.integer    :odoo_id,    null: false
      t.integer    :created_by_id, null: true
      t.timestamps limit: 3, null: false
    end
    add_index :odoo_references, %i[ticket_id odoo_model odoo_id], unique: true, name: 'index_odoo_references_unique'
    add_index :odoo_references, %i[odoo_model odoo_id]
  end

  def create_settings
    Setting.create_if_not_exists(
      title:       'Odoo integration',
      name:        'odoo_integration',
      area:        'Integration::Switch',
      description: 'Defines if the Odoo (https://www.odoo.com/) integration is enabled or not.',
      options:     {
        form: [
          {
            display: '',
            null:    true,
            name:    'odoo_integration',
            tag:     'boolean',
            options: { true => 'yes', false => 'no' },
          },
        ],
      },
      state:       false,
      preferences: {
        prio:           1,
        authentication: true,
        permission:     ['admin.integration'],
      },
      frontend:    true,
    )

    Setting.create_if_not_exists(
      title:       'Odoo config',
      name:        'odoo_config',
      area:        'Integration::Odoo',
      description: 'Defines the Odoo config.',
      options:     {},
      state:       {
        'endpoint'          => '',
        'web_url'           => '',
        'database'          => '',
        'api_key'           => '',
        'verify_ssl'        => true,
        'timesheet_sync'    => true,
        'contact_sync'      => false,
        'contact_sync_orgs' => false,
      },
      preferences: {
        prio:       2,
        permission: ['admin.integration'],
      },
      frontend:    false,
    )
  end

  def create_scheduler
    Scheduler.create_if_not_exists(
      name:   'Sync contact data from Odoo.',
      method: 'OdooIntegration::ContactSync.run',
      period: 1.hour,
      prio:   2,
      active: true,
      # First run after an hour: until Zammad is restarted after the
      # installation, the running scheduler does not know the new code.
      last_run: Time.zone.now,
    )
    Scheduler.create_if_not_exists(
      name:   'Book pending accounted time in Odoo.',
      method: 'OdooIntegration::Timesheet.retry_pending',
      period: 1.hour,
      prio:   2,
      active: true,
      last_run: Time.zone.now,
    )
  end
end
