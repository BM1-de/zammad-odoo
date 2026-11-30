# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Modal to create an Odoo task from a ticket. The task gets the ticket title,
# a link back to the ticket and the first customer message, and is linked to
# the ticket right away.
class App.OdooTaskCreate extends App.ControllerModal
  buttonClose: true
  buttonCancel: true
  buttonSubmit: __('Create task')
  head: __('Create Odoo task')

  content: =>
    content = $(App.view('integration/odoo_task_create')(
      title: @ticket.title
    ))

    content.on('change', '.js-customerOnly', => @loadProjects())
    content.on('input', '.js-projectQuery', _.debounce((=> @loadProjects()), 300))
    content.on('keydown', '.js-projectQuery', (e) ->
      e.preventDefault() if e.key is 'Enter'
    )

    @delay((=> @loadProjects()), 0)
    content

  loadProjects: =>
    customerOnly = @el.find('.js-customerOnly').prop('checked')

    @ajax(
      id:   'odoo-projects'
      type: 'GET'
      url:  "#{@apiPath}/integration/odoo/projects"
      data:
        ticket_id:     @ticket.id
        query:         @el.find('.js-projectQuery').val()
        customer_only: customerOnly
      processData: true
      success: (data) =>
        @renderProjects(data, customerOnly)
      error: (xhr, status) =>
        return if status is 'abort'
        @showAlert(App.i18n.translatePlain(xhr.responseJSON?.error_human || __('Loading failed.')))
    )

  renderProjects: (data, customerOnly) =>
    select = @el.find('.js-projectSelect')
    select.empty()
    for project in data.projects
      select.append($('<option>').val(project.id).text(project.name))

    hint = @el.find('.js-projectHint')
    if !data.customer_found
      @el.find('.js-customerOnly').prop('checked', false).prop('disabled', true)
      hint.text(App.i18n.translatePlain('No Odoo contact found for this customer.'))
    else if customerOnly && data.projects.length is 0
      hint.text(App.i18n.translatePlain('This customer has no matching projects. Remove the checkmark to see all projects.'))
    else if data.projects.length is 0
      hint.text(App.i18n.translatePlain('No matching projects.'))
    else
      hint.text('')

  onSubmit: (e) =>
    form   = @el.find('.js-taskForm')
    params = @formParam(form)
    return @showAlert(App.i18n.translatePlain(__('Please choose a project.'))) if !params.project_id

    @formDisable(form)
    @ajax(
      id:   'odoo-task-create'
      type: 'POST'
      url:  "#{@apiPath}/integration/odoo/ticket/#{@ticket.id}/task"
      data: JSON.stringify(
        project_id:  params.project_id
        name:        params.name
        description: params.description
      )
      success: =>
        @close()
        @notify(type: 'success', msg: __('The Odoo task was created and linked.'))
        @callback?()
      error: (xhr) =>
        @formEnable(form)
        @showAlert(App.i18n.translatePlain(xhr.responseJSON?.error_human || xhr.responseJSON?.error || __('The task could not be created.')))
    )
