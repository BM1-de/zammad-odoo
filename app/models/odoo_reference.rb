# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Links a ticket to one Odoo record (project, task, quotation/order, invoice).
# Kept in its own table instead of ticket.preferences so Odoo can ask the
# reverse question: which tickets belong to this record?
class OdooReference < ActiveRecord::Base
  belongs_to :ticket

  validates :odoo_model, presence: true, inclusion: { in: ->(_) { OdooIntegration::Records.models } }
  validates :odoo_id,    presence: true, numericality: { only_integer: true, greater_than: 0 }
  validates :odoo_id,    uniqueness: { scope: %i[ticket_id odoo_model] }

  scope :for_record, ->(model, id) { where(odoo_model: model, odoo_id: id) }
end
