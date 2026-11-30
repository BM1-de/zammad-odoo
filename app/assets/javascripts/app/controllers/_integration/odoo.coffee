# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class Odoo extends App.ControllerIntegrationBase
  featureIntegration: 'odoo_integration'
  featureName: 'Odoo'
  featureConfig: 'odoo_config'
  description: [
    [__('This service allows you to connect %s with %s.'), 'Odoo', 'Zammad']
    [__('Agents see the Odoo contact of the customer, link projects, tasks, quotations and invoices to tickets, create Odoo tasks from tickets and see the hours booked in Odoo; time accounted in Zammad is booked as Odoo timesheet.')]
  ]
  events:
    'change .js-switch input': 'switch'

  render: =>
    super
    new Form(
      el: @$('.js-form')
    )

    new App.HttpLog(
      el: @$('.js-log')
      facility: 'odoo'
    )

class Form extends App.Controller
  events:
    'submit form':            'update'
    'click .js-contactSync':  'contactSync'

  constructor: ->
    super
    @render()

  currentConfig: ->
    App.Setting.get('odoo_config') || {}

  render: =>
    @config = @currentConfig()
    @html(App.view('integration/odoo')(
      config:         @config
      timeAccounting: @Config.get('time_accounting')
    ))

  update: (e) =>
    e.preventDefault()
    params = @formParam(e.target)

    # Unchecked checkboxes are missing from the form data.
    for key in ['verify_ssl', 'timesheet_sync', 'contact_sync', 'contact_sync_orgs']
      params[key] = !!params[key]

    @formDisable(e.target)
    @ajax(
      id:   'odoo-config'
      type: 'POST'
      url:  "#{@apiPath}/integration/odoo/config"
      data: JSON.stringify(params)
      success: (data) =>
        @formEnable(e.target)
        if data.result isnt 'ok'
          new App.ErrorModal(
            message:   data.message
            container: @el.closest('.content')
          )
          return

        # Saved on the server already; only refresh the local copy.
        setting = App.Setting.findByAttribute('name', 'odoo_config')
        setting.state_current.value = data.config if setting
        @notify(type: 'success', msg: __('Update successful.'))
      error: (xhr, status) =>
        @formEnable(e.target)
        return if status is 'abort'
        @notify(
          type: 'error'
          msg:  xhr.responseJSON?.error_human || xhr.responseJSON?.error || __('Saving failed.')
        )
    )

  contactSync: (e) =>
    e.preventDefault()
    button = $(e.currentTarget)
    button.prop('disabled', true)

    @ajax(
      id:   'odoo-contact-sync'
      type: 'POST'
      url:  "#{@apiPath}/integration/odoo/contact_sync"
      success: (data) =>
        button.prop('disabled', false)
        stats = data.stats || {}
        @notify(
          type:    'success'
          msg:     App.i18n.translatePlain('Contact sync finished: %s users matched, %s updated, %s organizations created.', stats.users_matched || 0, stats.users_updated || 0, stats.organizations_created || 0)
          timeout: 6000
        )
      error: (xhr) =>
        button.prop('disabled', false)
        @notify(type: 'error', msg: xhr.responseJSON?.error_human || __('The request to Odoo failed.'))
    )

class State
  @current: ->
    App.Setting.get('odoo_integration')

App.Config.set(
  'IntegrationOdoo'
  {
    name: 'Odoo'
    target: '#system/integration/odoo'
    description: __('ERP for projects, tasks, quotations, invoices and timesheets.')
    controller: Odoo
    state: State
  }
  'NavBarIntegrations'
)
