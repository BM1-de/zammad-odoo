// Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
// SPDX-License-Identifier: AGPL-3.0-or-later

// The integration speaks REST (shared with the classic interface), so the
// desktop view calls it with the session cookie and the CSRF token.

import { getCSRFToken } from '#shared/server/apollo/utils/csrfToken.ts'

export interface OdooAttribute {
  name: string
  label: string
  value: string
}

export interface OdooRecord {
  model: string
  id: number
  title: string
  type: string
  url: string
  attributes: OdooAttribute[]
}

export interface OdooContact {
  id: number
  name: string
  company?: string
  email?: string
  phone?: string
  mobile?: string
  function?: string
  city?: string
  url: string
}

export interface OdooTimesheetProblem {
  reason: 'no_target' | 'no_employee' | 'retry'
  agents?: string[]
}

export interface OdooTimesheet {
  enabled: boolean
  target?: { model: string; id: number } | null
  pending?: number
  problems?: OdooTimesheetProblem[]
  chosen_task_id?: number | null
}

export interface OdooHours {
  total: string
  count: number
  lines: {
    date: string
    employee?: string
    hours: string
    description?: string
    record?: string
    from_zammad: boolean
  }[]
}

export interface OdooTicketData {
  contact?: OdooContact
  company?: OdooContact
  references: OdooRecord[]
  models: { model: string; label: string }[]
  timesheet: OdooTimesheet
  odoo_hours?: OdooHours | null
}

const BASE = '/api/v1/integration/odoo'

const request = async <T>(
  method: string,
  path: string,
  body?: Record<string, unknown>,
  query?: Record<string, string | number | boolean | undefined>,
): Promise<T> => {
  const params = new URLSearchParams()
  Object.entries(query || {}).forEach(([key, value]) => {
    if (value !== undefined) params.set(key, String(value))
  })

  const url = `${BASE}${path}${params.size ? `?${params}` : ''}`
  const headers: Record<string, string> = {
    Accept: 'application/json',
    'X-Requested-With': 'XMLHttpRequest',
  }
  const token = getCSRFToken()
  if (token) headers['X-CSRF-Token'] = token
  if (body) headers['Content-Type'] = 'application/json'

  const response = await fetch(url, {
    method,
    headers,
    credentials: 'same-origin',
    body: body ? JSON.stringify(body) : undefined,
  })

  const data = await response.json().catch(() => ({}))
  if (!response.ok) throw new Error(data.error_human || data.error || response.statusText)

  return data as T
}

export const useOdooApi = (ticketId: () => number | undefined) => ({
  load: () => request<OdooTicketData>('GET', `/ticket/${ticketId()}`),

  search: (model: string, query: string, customerOnly: boolean) =>
    request<{ records: OdooRecord[] }>('GET', '/search', undefined, {
      model,
      query,
      ticket_id: ticketId(),
      customer_only: customerOnly,
    }),

  link: (reference: { model: string; id: number } | { url: string }) =>
    request('POST', `/ticket/${ticketId()}/references`, reference),

  unlink: (model: string, id: number) =>
    request('DELETE', `/ticket/${ticketId()}/references`, { model, id }),

  projects: (query: string, customerOnly: boolean) =>
    request<{ projects: { id: number; name: string }[]; customer_found: boolean }>(
      'GET',
      '/projects',
      undefined,
      { ticket_id: ticketId(), query, customer_only: customerOnly },
    ),

  createTask: (projectId: number, name: string) =>
    request<{ task_id: number }>('POST', `/ticket/${ticketId()}/task`, {
      project_id: projectId,
      name,
    }),

  timesheet: (params: { task_id: number | null }) =>
    request<{ timesheet: OdooTimesheet }>('POST', `/ticket/${ticketId()}/timesheet`, params),
})
