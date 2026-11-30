# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Hooks the timesheet sync into Zammad's time accounting without touching the
# core model: every saved or removed entry queues a job, the job decides.
Rails.application.config.to_prepare do
  next if Ticket::TimeAccounting.include?(OdooIntegration::TimeAccountingHook)

  Ticket::TimeAccounting.include(OdooIntegration::TimeAccountingHook)
end
