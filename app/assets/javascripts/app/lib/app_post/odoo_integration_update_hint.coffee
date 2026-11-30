# Shows a newer release of the Odoo integration on the admin package page,
# next to the installed version, like Zammad's own update badge.
do ->
  controller = App.Config.get('Packages', 'NavBarAdmin')?.controller
  return if !controller

  render = controller::render
  controller::render = ->
    result = render.apply(@, arguments)
    item   = _.findWhere(@packages || [], name: 'OdooIntegration')
    return result if !item

    @ajax(
      id:    'odoo_integration_update'
      type:  'GET'
      url:   "#{@apiPath}/integration/odoo/update"
      success: (data) =>
        return if !data.update_available

        cell = @$("tr[data-id='#{item.id}'] td").eq(1)
        return if cell.find('.js-odooIntegrationUpdate').length

        badge = $('<a class="badge badge--closed js-odooIntegrationUpdate" target="_blank" rel="noopener noreferrer"></a>')
          .attr('href', data.url)
          .attr('title', App.i18n.translatePlain('Release notes'))
          .text(App.i18n.translatePlain('Update to %s', data.latest))
        cell.append(' ').append(badge)
      error: ->
    )
    result
