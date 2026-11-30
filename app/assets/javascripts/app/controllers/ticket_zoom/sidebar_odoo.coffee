# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Ticket sidebar "Odoo": the customer's Odoo contact, the linked Odoo records
# and the hours booked in Odoo.
class SidebarOdoo extends App.Controller
  sidebarItem: =>
    return if !@Config.get('odoo_integration')
    return if !@ticket or @ticket.currentView() isnt 'agent'

    @item = {
      name: 'odoo'
      badgeCallback: @badgeRender
      sidebarHead: __('Odoo')
      sidebarCallback: @showSidebar
      sidebarActions: [
        {
          title:    __('Link Odoo record')
          name:     'odoo-link'
          callback: @linkRecords
        },
        {
          title:    __('Create Odoo task')
          name:     'odoo-task'
          callback: @createTask
        },
      ]
    }
    @item

  badgeRender: (el) =>
    @badgeEl = el
    @badgeRenderLocal()

  badgeRenderLocal: =>
    return if !@badgeEl
    @badgeEl.html(App.view('generic/sidebar_tabs_item')(
      name: 'odoo'
      icon: 'chain'
      counterPossible: true
      counter: @data?.references?.length || ''
    ))

  showSidebar: (el) =>
    @el = el
    @load()

  shown: =>
    @load()

  reload: =>
    @load(true)

  load: (force = false) =>
    return if !@ticket?.id
    return @render() if !force && @loadedAt && @loadedAt > new Date().getTime() - 5000 && @data

    @loadedAt = new Date().getTime()
    @html(App.view('generic/page_loading')()) if !@data

    @ajax(
      id:   "odoo-#{@ticket.id}"
      type: 'GET'
      url:  "#{@apiPath}/integration/odoo/ticket/#{@ticket.id}"
      success: (data) =>
        @data = data
        @render()
      error: (xhr, status) =>
        return if status is 'abort'
        @showError(xhr)
    )

  render: =>
    return if !@data

    grouped = _.groupBy(@data.references, 'model')
    groups  = _.map(@data.models, (model) ->
      label:   model.label
      records: grouped[model.model] || []
    )

    tasks  = _.filter(@data.references, (record) -> record.model is 'project.task')
    target = @data.timesheet?.target
    targetRecord = target && _.find(@data.references, (record) -> record.model is target.model && record.id is target.id)

    content = $(App.view('ticket_zoom/sidebar_odoo')(
      contact:   @data.contact
      company:   @data.company
      groups:    _.filter(groups, (group) -> group.records.length > 0)
      empty:     _.isEmpty(@data.references)
      timesheet:    @data.timesheet
      odooHours:    @data.odoo_hours
      targetRecord: targetRecord
      tasks:        tasks
      editable:  @ticket.editable()
    ))

    content.on('click', '.js-remove', @removeRecord)
    content.on('click', '.js-link', (e) =>
      e.preventDefault()
      @linkRecords()
    )
    content.on('change', '.js-timesheetTask', @chooseTimesheetTask)

    @html(content)
    @badgeRenderLocal()

  showError: (xhr) =>
    message = xhr?.responseJSON?.error_human || xhr?.responseJSON?.error || __('Loading failed.')
    @html($('<div class="sidebar-block"></div>').text(App.i18n.translatePlain(message)))

  linkRecords: =>
    return if !@data
    new App.OdooRecordSelector(
      container: @el.closest('.content')
      ticket:    @ticket
      models:    @data.models
      linked:    _.map(@data.references, (record) -> "#{record.model}:#{record.id}")
      callback:  => @load(true)
    )

  createTask: =>
    new App.OdooTaskCreate(
      container: @el.closest('.content')
      ticket:    @ticket
      callback:  => @load(true)
    )

  removeRecord: (e) =>
    e.preventDefault()
    target = $(e.currentTarget)

    @ajax(
      id:   "odoo-remove-#{@ticket.id}"
      type: 'DELETE'
      url:  "#{@apiPath}/integration/odoo/ticket/#{@ticket.id}/references"
      data: JSON.stringify(model: target.data('model'), id: target.data('id'))
      success: => @load(true)
      error: (xhr) => @notifyError(xhr)
    )

  chooseTimesheetTask: (e) =>
    @timesheetRequest(task_id: $(e.currentTarget).val())

  timesheetRequest: (params, callback) =>
    @ajax(
      id:   "odoo-timesheet-#{@ticket.id}"
      type: 'POST'
      url:  "#{@apiPath}/integration/odoo/ticket/#{@ticket.id}/timesheet"
      data: JSON.stringify(params)
      success: (data) =>
        @data.timesheet = data.timesheet if @data
        @render()
        callback?(data)
      error: (xhr) => @notifyError(xhr)
    )

  notifyError: (xhr) =>
    @notify(
      type:    'error'
      msg:     xhr?.responseJSON?.error_human || xhr?.responseJSON?.error || __('The request to Odoo failed.')
      timeout: 6000
    )

App.Config.set('550-Odoo', SidebarOdoo, 'TicketZoomSidebar')
