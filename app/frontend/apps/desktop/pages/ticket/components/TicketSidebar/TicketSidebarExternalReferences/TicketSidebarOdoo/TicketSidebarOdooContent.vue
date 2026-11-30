<!-- Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH -->
<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

<script setup lang="ts">
import { computed, ref, watch } from 'vue'

import { NotificationTypes, useNotifications } from '#shared/components/CommonNotifications/index.ts'
import { i18n } from '#shared/i18n.ts'
import type { ObjectLike } from '#shared/types/utils.ts'

import CommonButton from '#desktop/components/CommonButton/CommonButton.vue'
import CommonLoader from '#desktop/components/CommonLoader/CommonLoader.vue'
import type { MenuItem } from '#desktop/components/CommonPopoverMenu/types.ts'
import type { TicketSidebarPlugin } from '#desktop/pages/ticket/components/TicketSidebar/plugins/types.ts'
import TicketSidebarContent from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarContent.vue'
import ExternalReferenceContent from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarExternalReferences/ExternalReferenceContent.vue'
import ExternalReferenceLink from '#desktop/pages/ticket/components/TicketSidebar/TicketSidebarExternalReferences/ExternalReferenceLink.vue'

import {
  type OdooRecord,
  type OdooTicketData,
  type OdooTimesheetProblem,
  useOdooApi,
} from './useOdooApi.ts'

interface Props {
  sidebarPlugin: TicketSidebarPlugin
  ticketId?: number
  ticketUpdatedAt?: string
  isTicketEditable: boolean
}

const props = defineProps<Props>()

const emit = defineEmits<{
  'linked-count': [number]
}>()

const persistentStates = defineModel<ObjectLike>({ required: true })

const api = useOdooApi(() => props.ticketId)
const { notify } = useNotifications()

const data = ref<OdooTicketData>()
const loading = ref(true)
const error = ref<string | null>(null)

const notifyError = (e: unknown) =>
  notify({
    type: NotificationTypes.Error,
    message: e instanceof Error ? e.message : __('The request to Odoo failed.'),
  })

const load = async () => {
  if (!props.ticketId) return

  try {
    data.value = await api.load()
    error.value = null
    emit('linked-count', data.value.references.length)
  } catch (e) {
    error.value = e instanceof Error ? e.message : __('Loading failed.')
  } finally {
    loading.value = false
  }
}

// Reload when the ticket changes: linking touches the ticket, so other open
// sessions follow along.
watch(() => [props.ticketId, props.ticketUpdatedAt], load, { immediate: true })

const groups = computed(() =>
  (data.value?.models || [])
    .map((model) => ({
      label: model.label,
      records: (data.value?.references || []).filter((record) => record.model === model.model),
    }))
    .filter((group) => group.records.length > 0),
)

const tasks = computed(() =>
  (data.value?.references || []).filter((record) => record.model === 'project.task'),
)

const visibleAttributes = (record: OdooRecord) =>
  record.attributes.filter((attribute) => !(attribute.name === 'partner_id' && data.value?.contact))

const unlink = async (record: OdooRecord) => {
  try {
    await api.unlink(record.model, record.id)
    await load()
  } catch (e) {
    notifyError(e)
  }
}

// --- linking -----------------------------------------------------------------

const panel = ref<'link' | 'task' | null>(null)
const searchModel = ref('')
const searchQuery = ref('')
const customerOnly = ref(true)
const searchResults = ref<OdooRecord[]>([])
const searching = ref(false)

const linkedKeys = computed(
  () => new Set((data.value?.references || []).map((record) => `${record.model}:${record.id}`)),
)

const isUrl = computed(() => /^https?:\/\//.test(searchQuery.value.trim()))

let searchTimer: ReturnType<typeof setTimeout> | undefined

const search = () => {
  clearTimeout(searchTimer)
  if (isUrl.value || !searchModel.value) return

  searchTimer = setTimeout(async () => {
    searching.value = true
    try {
      const result = await api.search(searchModel.value, searchQuery.value.trim(), customerOnly.value)
      searchResults.value = result.records
    } catch (e) {
      notifyError(e)
    } finally {
      searching.value = false
    }
  }, 300)
}

watch([searchModel, searchQuery, customerOnly], search)

const openLinkPanel = () => {
  panel.value = 'link'
  searchModel.value ||= data.value?.models[0]?.model || ''
  search()
}

const link = async (reference: { model: string; id: number } | { url: string }) => {
  try {
    await api.link(reference)
    notify({ type: NotificationTypes.Success, message: __('The Odoo record was linked.') })
    if ('url' in reference) searchQuery.value = ''
    await load()
  } catch (e) {
    notifyError(e)
  }
}

// --- task --------------------------------------------------------------------

const projects = ref<{ id: number; name: string }[]>([])
const taskProject = ref<number>()
const taskName = ref('')
const creatingTask = ref(false)
const projectQuery = ref('')
const projectsCustomerOnly = ref(true)
const customerFound = ref(true)

let projectTimer: ReturnType<typeof setTimeout> | undefined

const loadProjects = async () => {
  try {
    const result = await api.projects(projectQuery.value.trim(), projectsCustomerOnly.value)
    customerFound.value = result.customer_found
    if (!result.customer_found) projectsCustomerOnly.value = false
    projects.value = result.projects
    if (!projects.value.some((project) => project.id === taskProject.value))
      taskProject.value = projects.value[0]?.id
  } catch (e) {
    notifyError(e)
  }
}

watch([projectQuery, projectsCustomerOnly], () => {
  if (panel.value !== 'task') return
  clearTimeout(projectTimer)
  projectTimer = setTimeout(loadProjects, 300)
})

const projectHint = computed(() => {
  if (!customerFound.value) return __('No Odoo contact found for this customer.')
  if (projects.value.length) return null
  return projectsCustomerOnly.value
    ? __('This customer has no matching projects. Remove the checkmark to see all projects.')
    : __('No matching projects.')
})

const openTaskPanel = async () => {
  panel.value = 'task'
  await loadProjects()
}

const createTask = async () => {
  if (!taskProject.value) return

  creatingTask.value = true
  try {
    await api.createTask(taskProject.value, taskName.value)
    notify({ type: NotificationTypes.Success, message: __('The Odoo task was created and linked.') })
    panel.value = null
    taskName.value = ''
    await load()
  } catch (e) {
    notifyError(e)
  } finally {
    creatingTask.value = false
  }
}

// --- timesheet ---------------------------------------------------------------

const chooseTimesheetTask = async (event: Event) => {
  const value = (event.target as HTMLSelectElement).value
  try {
    const result = await api.timesheet({ task_id: value ? Number(value) : null })
    if (data.value) data.value.timesheet = result.timesheet
  } catch (e) {
    notifyError(e)
  }
}

const timesheetTarget = computed(() => {
  const target = data.value?.timesheet?.target
  if (!target) return undefined
  return data.value?.references.find(
    (record) => record.model === target.model && record.id === target.id,
  )
})

const problemText = (problem: OdooTimesheetProblem) => {
  if (problem.reason === 'no_target')
    return i18n.t(
      'No Odoo task or project linked yet. Accounted time is booked as soon as one is linked.',
    )
  if (problem.reason === 'no_employee')
    return i18n.t(
      'No Odoo employee with the email address of: %s. Their time is booked once the employee exists.',
      (problem.agents || []).join(', '),
    )
  return i18n.t('Some accounted time is not in Odoo yet and will be booked in the next hourly run.')
}

const actions = computed((): MenuItem[] => [
  {
    key: 'odoo-link',
    label: __('Link Odoo record'),
    icon: 'link-45deg',
    show: () => props.isTicketEditable,
    onClick: openLinkPanel,
  },
  {
    key: 'odoo-task',
    label: __('Create Odoo task'),
    icon: 'plus-square',
    show: () => props.isTicketEditable,
    onClick: openTaskPanel,
  },
])

const inputClass =
  'w-full rounded-lg bg-blue-200 px-2.5 py-1.5 text-sm text-black outline-hidden dark:bg-gray-700 dark:text-white'
</script>

<template>
  <TicketSidebarContent
    v-model="persistentStates.scrollPosition"
    :title="sidebarPlugin.title"
    :icon="sidebarPlugin.icon"
    :actions="actions"
  >
    <CommonLoader :loading="loading" :error="error">
      <div class="space-y-6" tabindex="-1">
        <div v-if="data?.contact || data?.company" class="space-y-2" role="group">
          <ExternalReferenceContent :label="$t('Odoo contact')">
            <div class="flex flex-col gap-0.5">
              <CommonLink
                v-if="data?.contact"
                size="medium"
                external
                open-in-new-tab
                :link="data.contact.url"
              >
                {{ data.contact.name }}
              </CommonLink>
              <CommonLabel v-if="data?.contact?.function" class="text-muted!">
                {{ data.contact.function }}
              </CommonLabel>
              <CommonLabel v-if="data?.contact?.phone">{{ data.contact.phone }}</CommonLabel>
              <CommonLink
                v-if="data?.company && data.company.id !== data.contact?.id"
                size="medium"
                external
                open-in-new-tab
                :link="data.company.url"
              >
                {{ data.company.name }}
              </CommonLink>
            </div>
          </ExternalReferenceContent>
        </div>
        <CommonLabel v-else class="text-muted!">
          {{ $t('No Odoo contact found for this customer.') }}
        </CommonLabel>

        <div v-for="group in groups" :key="group.label" class="space-y-4" role="group">
          <CommonLabel size="small" class="text-muted! uppercase">{{ $t(group.label) }}</CommonLabel>
          <div v-for="record in group.records" :key="record.id" class="group space-y-2">
            <ExternalReferenceLink
              :id="record.id"
              :title="record.title"
              :link="record.url"
              :is-editable="isTicketEditable"
              :tooltip="$t('Remove link')"
              @remove="unlink(record)"
            />
            <ExternalReferenceContent
              v-for="attribute in visibleAttributes(record)"
              :key="attribute.name"
              :label="attribute.label"
              :values="[attribute.value]"
            />
          </div>
        </div>

        <CommonButton
          v-if="!data?.references.length && isTicketEditable && panel !== 'link'"
          size="medium"
          variant="primary"
          class="block w-full"
          @click="openLinkPanel"
        >
          {{ $t('Link Odoo record') }}
        </CommonButton>

        <div v-if="panel === 'link'" class="space-y-2 rounded-lg border border-neutral-100 p-2 dark:border-gray-900">
          <CommonLabel size="small" class="text-muted!">{{ $t('Link Odoo record') }}</CommonLabel>
          <select v-model="searchModel" :class="inputClass" :aria-label="$t('Type')">
            <option v-for="model in data?.models" :key="model.model" :value="model.model">
              {{ $t(model.label) }}
            </option>
          </select>
          <input
            v-model="searchQuery"
            type="search"
            :class="inputClass"
            :placeholder="$t('Search by name or number, or paste a link from Odoo')"
          />
          <label class="flex items-center gap-2 text-sm">
            <input v-model="customerOnly" type="checkbox" />
            {{ $t('Only records of this customer') }}
          </label>

          <CommonButton v-if="isUrl" size="small" variant="primary" @click="link({ url: searchQuery.trim() })">
            {{ $t('Link this URL') }}
          </CommonButton>

          <template v-else>
            <CommonLabel v-if="searching" class="text-muted!">{{ $t('Searching…') }}</CommonLabel>
            <CommonLabel v-else-if="!searchResults.length" class="text-muted!">
              {{ $t('No matching Odoo records.') }}
            </CommonLabel>
            <div v-for="record in searchResults" :key="record.id" class="flex items-start gap-2">
              <div class="grow">
                <CommonLink size="medium" external open-in-new-tab :link="record.url">{{ record.title }}</CommonLink>
                <CommonLabel size="small" class="block text-muted!">
                  {{ record.attributes.slice(0, 3).map((attribute) => attribute.value).join(' · ') }}
                </CommonLabel>
              </div>
              <CommonButton
                v-if="!linkedKeys.has(`${record.model}:${record.id}`)"
                v-tooltip="$t('Link record')"
                icon="plus"
                size="small"
                @click="link({ model: record.model, id: record.id })"
              />
            </div>
          </template>

          <CommonButton size="small" variant="secondary" @click="panel = null">{{ $t('Close') }}</CommonButton>
        </div>

        <div v-if="panel === 'task'" class="space-y-2 rounded-lg border border-neutral-100 p-2 dark:border-gray-900">
          <CommonLabel size="small" class="text-muted!">{{ $t('Create Odoo task') }}</CommonLabel>
          <input
            v-model="projectQuery"
            type="search"
            :class="inputClass"
            :placeholder="$t('Search projects')"
          />
          <label class="flex items-center gap-2 text-sm">
            <input v-model="projectsCustomerOnly" type="checkbox" :disabled="!customerFound" />
            {{ $t('Only projects of this customer') }}
          </label>
          <select v-model="taskProject" :class="inputClass" :aria-label="$t('Project')">
            <option v-for="project in projects" :key="project.id" :value="project.id">{{ project.name }}</option>
          </select>
          <CommonLabel v-if="projectHint" size="small" class="block text-muted!">{{ $t(projectHint) }}</CommonLabel>
          <input
            v-model="taskName"
            type="text"
            :class="inputClass"
            :placeholder="$t('Task title (empty: ticket title)')"
          />
          <div class="flex gap-2">
            <CommonButton size="small" variant="primary" :disabled="creatingTask || !taskProject" @click="createTask">
              {{ $t('Create task') }}
            </CommonButton>
            <CommonButton size="small" variant="secondary" @click="panel = null">{{ $t('Cancel') }}</CommonButton>
          </div>
        </div>

        <div v-if="data?.odoo_hours" class="space-y-2" role="group">
          <ExternalReferenceContent
            :label="$t('Hours in Odoo')"
            :values="[`${data.odoo_hours.total} · ${$t('in %s entries', data.odoo_hours.count)}`]"
          />
          <div v-for="(line, index) in data.odoo_hours.lines" :key="index" class="flex flex-col">
            <div class="flex gap-2">
              <CommonLabel size="small" class="grow text-muted!">
                {{ line.date }}<template v-if="line.employee"> · {{ line.employee }}</template>
              </CommonLabel>
              <CommonLabel size="small" class="text-normal">{{ line.hours }}</CommonLabel>
            </div>
            <CommonLabel v-if="line.description" size="small" class="block">{{ line.description }}</CommonLabel>
          </div>
        </div>

        <div
          v-if="data?.timesheet?.enabled && (timesheetTarget || data.timesheet.problems?.length)"
          class="space-y-2"
          role="group"
        >
          <template v-if="timesheetTarget">
            <CommonLabel size="small" class="block text-muted!">
              {{ $t('Accounted time is booked on:') }}
            </CommonLabel>
            <select
              v-if="tasks.length > 1 && isTicketEditable"
              :class="inputClass"
              :value="data.timesheet.chosen_task_id || ''"
              :aria-label="$t('Accounted time is booked on:')"
              @change="chooseTimesheetTask"
            >
              <option value="">{{ $t('Most recently linked task') }}: {{ tasks[tasks.length - 1]?.title }}</option>
              <option v-for="task in tasks" :key="task.id" :value="task.id">{{ task.title }}</option>
            </select>
            <CommonLabel v-else class="block">{{ timesheetTarget.title }}</CommonLabel>
          </template>
          <CommonAlert
            v-for="(problem, index) in data.timesheet.problems"
            :key="index"
            variant="warning"
          >
            {{ problemText(problem) }}
          </CommonAlert>
        </div>
      </div>
    </CommonLoader>
  </TicketSidebarContent>
</template>
