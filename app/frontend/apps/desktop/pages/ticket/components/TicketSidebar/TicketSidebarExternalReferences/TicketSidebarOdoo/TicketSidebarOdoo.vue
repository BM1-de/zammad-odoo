<!-- Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH -->
<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'

import { usePersistentStates } from '#desktop/pages/ticket/composables/usePersistentStates.ts'
import {
  type TicketSidebarEmits,
  type TicketSidebarProps,
  TicketSidebarButtonBadgeType,
} from '#desktop/pages/ticket/types/sidebar.ts'

import TicketSidebarWrapper from '../../TicketSidebarWrapper.vue'

import TicketSidebarOdooContent from './TicketSidebarOdooContent.vue'

const props = defineProps<TicketSidebarProps>()
const emit = defineEmits<TicketSidebarEmits>()

const { persistentStates } = usePersistentStates()

const linkedCount = ref(0)

const badge = computed(() =>
  linkedCount.value
    ? {
        label: __('Linked records'),
        type: TicketSidebarButtonBadgeType.Default,
        value: linkedCount.value,
      }
    : undefined,
)

const isTicketEditable = computed(() => props.context.isTicketEditable?.value ?? false)

onMounted(() => emit('show'))
</script>

<template>
  <TicketSidebarWrapper
    :key="sidebar"
    :sidebar="sidebar"
    :sidebar-plugin="sidebarPlugin"
    :selected="selected"
    :badge="badge"
  >
    <TicketSidebarOdooContent
      v-model="persistentStates"
      :sidebar-plugin="sidebarPlugin"
      :ticket-id="context.ticket?.value?.internalId"
      :ticket-updated-at="context.ticket?.value?.updatedAt"
      :is-ticket-editable="isTicketEditable"
      @linked-count="linkedCount = $event"
    />
  </TicketSidebarWrapper>
</template>
