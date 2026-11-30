# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

# Modal to link Odoo records to a ticket: search by type and name (by default
# only the ticket customer's records) or paste a link copied from Odoo.
class App.OdooRecordSelector extends App.ControllerModal
  buttonClose: true
  buttonCancel: true
  buttonSubmit: __('Link selected')
  head: __('Link Odoo record')
  large: true

  content: =>
    content = $(App.view('integration/odoo_record_selector')(
      models: @models
    ))

    content.on('change', '.js-model, .js-customerOnly', => @search())
    content.on('input', '.js-query', _.debounce((=> @search()), 300))
    content.on('keydown', '.js-query', (e) ->
      e.preventDefault() if e.key is 'Enter'
    )

    @delay((=> @search()), 0)
    content

  search: =>
    params = @formParam(@el.find('.js-search'))
    query  = (params.query || '').trim()

    if query.match(/^https?:\/\//)
      @el.find('.js-result').html(App.view('integration/odoo_record_result')(url: query))
      return

    @ajax(
      id:   'odoo-record-search'
      type: 'GET'
      url:  "#{@apiPath}/integration/odoo/search"
      data:
        model:         params.model
        query:         query
        ticket_id:     @ticket.id
        customer_only: !!params.customer_only
      processData: true
      success: (data) =>
        @el.find('.js-result').html(App.view('integration/odoo_record_result')(
          records: data.records
          linked:  @linked
        ))
      error: (xhr, status) =>
        return if status is 'abort'
        @showAlert(App.i18n.translatePlain(xhr.responseJSON?.error_human || __('Loading failed.')))
    )

  onSubmit: (e) =>
    form   = @el.find('.js-result')
    params = @formParam(form)

    requests = []
    if params.url
      requests.push(url: params.url)
    else
      selected = params.record
      selected = [selected] if selected && !_.isArray(selected)
      for value in selected || []
        [model, id] = value.split(':')
        requests.push(model: model, id: id)

    return if _.isEmpty(requests)

    @formDisable(form)
    @linkNext(requests, form)

  linkNext: (requests, form) =>
    if _.isEmpty(requests)
      @close()
      @callback?()
      return

    @ajax(
      id:   "odoo-link-#{requests.length}"
      type: 'POST'
      url:  "#{@apiPath}/integration/odoo/ticket/#{@ticket.id}/references"
      data: JSON.stringify(requests.shift())
      success: => @linkNext(requests, form)
      error: (xhr) =>
        @formEnable(form)
        @showAlert(App.i18n.translatePlain(xhr.responseJSON?.error_human || xhr.responseJSON?.error || __('The record could not be linked.')))
    )
