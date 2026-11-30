// Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
// SPDX-License-Identifier: AGPL-3.0-or-later

import { useApplicationStore } from '#shared/stores/application.ts'

import TicketSidebarOdoo from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarExternalReferences/TicketSidebarOdoo/TicketSidebarOdoo.vue'
import { TicketSidebarScreenType } from '#desktop/pages/ticket/types/sidebar.ts'

import type { TicketSidebarPlugin } from './types.ts'

export default <TicketSidebarPlugin>{
  title: __('Odoo'),
  component: TicketSidebarOdoo,
  permissions: ['ticket.agent'],
  screens: [TicketSidebarScreenType.TicketDetailView],
  views: ['agent'],
  icon: 'link-45deg',
  order: 5500,
  available: () => !!(useApplicationStore().config as Record<string, unknown>).odoo_integration,
}
