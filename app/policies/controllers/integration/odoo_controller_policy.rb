# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class Controllers::Integration::OdooControllerPolicy < Controllers::ApplicationControllerPolicy
  permit! %i[show search add_reference remove_reference projects create_task timesheet tickets], to: 'ticket.agent'
  permit! %i[verify save_config contact_sync], to: 'admin.integration'
  permit! :update_info, to: 'admin.package'
end
