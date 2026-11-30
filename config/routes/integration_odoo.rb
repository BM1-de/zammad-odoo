# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

Zammad::Application.routes.draw do
  api_path = Rails.configuration.api_path
  base     = "#{api_path}/integration/odoo"

  match "#{base}/verify",                        to: 'integration/odoo#verify',           via: :post
  match "#{base}/config",                        to: 'integration/odoo#save_config',      via: :post
  match "#{base}/update",                        to: 'integration/odoo#update_info',      via: :get
  match "#{base}/contact_sync",                  to: 'integration/odoo#contact_sync',     via: :post
  match "#{base}/search",                        to: 'integration/odoo#search',           via: :get
  match "#{base}/projects",                      to: 'integration/odoo#projects',         via: :get
  match "#{base}/tickets",                       to: 'integration/odoo#tickets',          via: :get
  match "#{base}/ticket/:ticket_id",             to: 'integration/odoo#show',             via: :get
  match "#{base}/ticket/:ticket_id/references",  to: 'integration/odoo#add_reference',    via: :post
  match "#{base}/ticket/:ticket_id/references",  to: 'integration/odoo#remove_reference', via: :delete
  match "#{base}/ticket/:ticket_id/task",        to: 'integration/odoo#create_task',      via: :post
  match "#{base}/ticket/:ticket_id/timesheet",   to: 'integration/odoo#timesheet',        via: :post
end
