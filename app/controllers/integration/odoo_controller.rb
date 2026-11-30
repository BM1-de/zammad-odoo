# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

class Integration::OdooController < ApplicationController
  prepend_before_action :authenticate_and_authorize!
  before_action :ensure_enabled, except: %i[verify save_config update_info]

  rescue_from OdooIntegration::Client::Error do |e|
    render json: { error: e.message, error_human: e.message }, status: :bad_gateway
  end

  CONFIG_KEYS = %w[endpoint web_url database api_key verify_ssl timesheet_sync timesheet_minutes_per_unit contact_sync contact_sync_orgs].freeze
  MASK        = ApplicationController::HandlesSensitiveParams::SENSITIVE_MASK

  # GET /integration/odoo/update — newer release for the admin package page.
  def update_info
    render json: OdooIntegration::UpdateCheck.info
  end

  # POST /integration/odoo/verify
  def verify
    client = client_for(submitted_config)
    context = client.call('res.users', 'context_get')
    models  = OdooIntegration::Records.new(client: client).available_models

    render json: { result: 'ok', user_id: context['uid'], lang: context['lang'], models: models }
  rescue OdooIntegration::Client::Error => e
    render json: { result: 'failed', message: e.message }
  end

  # POST /integration/odoo/config — verifies the connection, then saves.
  def save_config
    values = submitted_config
    client_for(values).call('res.users', 'context_get')

    Setting.set('odoo_config', values)
    render json: { result: 'ok', config: values.merge('api_key' => MASK) }
  rescue OdooIntegration::Client::Error => e
    render json: { result: 'failed', message: e.message }
  end

  # GET /integration/odoo/ticket/:ticket_id
  def show
    ticket = find_ticket(:show?)
    lang   = OdooIntegration.odoo_lang(current_user)
    client = OdooIntegration::Client.from_settings

    contacts = OdooIntegration::Contacts.new(client: client, lang: lang)
    contact  = contacts.partner_for_user(ticket.customer)
    company  = contacts.partner_for_organization(ticket.organization, member_partner: contact) if ticket.organization
    company ||= contact && contacts.company_of(contact)

    records = OdooIntegration::Records.new(client: client, lang: lang)
    references = OdooReference.where(ticket_id: ticket.id).order(:id).pluck(:odoo_model, :odoo_id)

    render json: {
      contact:    contacts.serialize(contact),
      company:    contacts.serialize(company),
      references: records.find(references),
      models:     records.available_models.map { |model| { model: model, label: OdooIntegration::Records::TYPES[model][:label] } },
      timesheet:  timesheet_status(ticket),
      odoo_hours: odoo_hours(ticket, client, lang),
      odoo_url:   client.web_url,
    }
  end

  # GET /integration/odoo/search?model=&query=&ticket_id=&customer_only=
  def search
    model = params.require(:model)
    raise Exceptions::UnprocessableContent, __('This Odoo record type is not supported.') if !OdooIntegration::Records.valid_model?(model)

    lang       = OdooIntegration.odoo_lang(current_user)
    client     = OdooIntegration::Client.from_settings
    partner_id = customer_partner_id(client, lang) if ActiveModel::Type::Boolean.new.cast(params[:customer_only])

    render json: { records: OdooIntegration::Records.new(client: client, lang: lang).search(model, query: params[:query], partner_id: partner_id) }
  end

  # POST /integration/odoo/ticket/:ticket_id/references  { model, id } or { url }
  def add_reference
    ticket = find_ticket(:update?)
    model, id = reference_params

    reference = OdooReference.find_or_initialize_by(ticket_id: ticket.id, odoo_model: model, odoo_id: id)
    if reference.new_record?
      record = OdooIntegration::Records.new(lang: OdooIntegration.odoo_lang(current_user)).fetch(model, [id]).first
      raise Exceptions::UnprocessableContent, __('The Odoo record could not be found.') if record.nil?

      reference.created_by_id = current_user.id
      reference.save!
      touch_ticket(ticket)
      book_pending_time(ticket)
    end

    render json: { result: 'ok' }
  end

  # DELETE /integration/odoo/ticket/:ticket_id/references  { model, id }
  def remove_reference
    ticket = find_ticket(:update?)
    OdooReference.where(ticket_id: ticket.id, odoo_model: params.require(:model), odoo_id: params.require(:id).to_i).destroy_all
    touch_ticket(ticket)

    render json: { result: 'ok' }
  end

  # GET /integration/odoo/projects?ticket_id=&query=&customer_only=
  def projects
    lang       = OdooIntegration.odoo_lang(current_user)
    client     = OdooIntegration::Client.from_settings
    partner_id = customer_partner_id(client, lang)
    rows       = OdooIntegration::Tasks.new(client: client, lang: lang).projects(
      partner_id:    partner_id,
      query:         params[:query],
      customer_only: ActiveModel::Type::Boolean.new.cast(params[:customer_only]),
    )

    render json: {
      projects:       rows.map { |row| { id: row['id'], name: row['display_name'] } },
      customer_found: partner_id.present?,
    }
  end

  # POST /integration/odoo/ticket/:ticket_id/task  { project_id, name, description }
  def create_task
    ticket = find_ticket(:update?)
    task_id = OdooIntegration::Tasks.new(lang: OdooIntegration.odoo_lang(current_user)).create(
      ticket:      ticket,
      project_id:  params.require(:project_id),
      name:        params[:name],
      description: params[:description],
      agent:       current_user,
    )
    touch_ticket(ticket)
    book_pending_time(ticket)

    render json: { result: 'ok', task_id: task_id }
  end

  # POST /integration/odoo/ticket/:ticket_id/timesheet  { task_id }
  # Chooses the task Zammad books time on; empty = the most recently linked.
  def timesheet
    ticket = find_ticket(:update?)

    ticket.with_lock do
      ticket.preferences['odoo'] ||= {}
      ticket.preferences['odoo']['timesheet_task_id'] = params[:task_id].presence&.to_i
      ticket.save!
    end
    book_pending_time(ticket)

    render json: { result: 'ok', timesheet: timesheet_status(ticket) }
  end

  # POST /integration/odoo/contact_sync
  def contact_sync
    stats = UserInfo.ensure_current_user_id { OdooIntegration::ContactSync.new.run }
    render json: { result: 'ok', stats: stats }
  end

  # GET /integration/odoo/tickets?model=&id=   or   ?partner_ids[]=&emails[]=
  # Used by the Odoo module to list the tickets behind a record or contact.
  def tickets
    scope = TicketPolicy::ReadScope.new(current_user).resolve

    ids = if params[:model].present?
            OdooReference.for_record(params[:model], params[:id].to_i).pluck(:ticket_id)
          else
            partner_ids = Array(params[:partner_ids]).map(&:to_i).select(&:positive?)
            raise Exceptions::UnprocessableContent, __('Please give an Odoo record or contact.') if partner_ids.empty? && params[:emails].blank?

            tickets_for_partners(partner_ids, Array(params[:emails]))
          end

    list = scope.where(id: ids).reorder(updated_at: :desc).limit(params.fetch(:limit, 50).to_i.clamp(1, 200))

    render json: { tickets: list.map { |ticket| serialize_ticket(ticket) } }
  end

  private

  def ensure_enabled
    raise Exceptions::UnprocessableContent, __('The Odoo integration is not enabled.') if !OdooIntegration.enabled?
  end

  def find_ticket(permission)
    ticket = Ticket.find(params[:ticket_id])
    authorize!(ticket, permission)
    ticket
  end

  def submitted_config
    stored = OdooIntegration.config
    values = params.permit(*CONFIG_KEYS).to_h.slice(*CONFIG_KEYS)
    values['api_key'] = stored[:api_key] if values['api_key'].blank? || values['api_key'] == MASK
    stored.to_h.slice(*CONFIG_KEYS).merge(values)
  end

  def client_for(values)
    OdooIntegration::Client.new(
      endpoint:   values['endpoint'],
      database:   values['database'],
      api_key:    values['api_key'],
      verify_ssl: values.fetch('verify_ssl', true),
      web_url:    values['web_url'],
    )
  end

  def reference_params
    if params[:url].present?
      parsed = OdooIntegration::Records.parse_url(params[:url])
      raise Exceptions::UnprocessableContent, __('This link does not point to a supported Odoo record.') if parsed.nil?

      return parsed
    end

    model = params.require(:model)
    raise Exceptions::UnprocessableContent, __('This Odoo record type is not supported.') if !OdooIntegration::Records.valid_model?(model)

    [model, params.require(:id).to_i]
  end

  def customer_partner_id(client, lang)
    return nil if params[:ticket_id].blank?

    ticket = Ticket.find(params[:ticket_id])
    authorize!(ticket, :show?)

    contacts = OdooIntegration::Contacts.new(client: client, lang: lang)
    contact  = contacts.partner_for_user(ticket.customer)
    company  = contacts.partner_for_organization(ticket.organization, member_partner: contact) if ticket.organization
    (company || contact)&.dig('commercial_partner_id', 0) || (company || contact)&.dig('id')
  end

  def timesheet_status(ticket)
    OdooIntegration::Timesheet.new.status(ticket).merge(chosen_task_id: ticket.preferences.dig('odoo', 'timesheet_task_id'))
  end

  def odoo_hours(ticket, client, lang)
    OdooIntegration::Timesheet.new(client: client).odoo_hours(ticket, lang: lang)
  rescue OdooIntegration::Client::Error => e
    Rails.logger.warn "Odoo hours of ticket #{ticket.id} not read: #{e.message}"
    nil
  end

  # Entries booked before anything was linked go to Odoo now.
  def book_pending_time(ticket)
    return if !OdooIntegration::Timesheet.enabled?
    return if !ticket.ticket_time_accounting.exists?

    OdooTimesheetSyncJob.perform_later('ticket', ticket.id)
  end

  # Tickets of the given Odoo contacts: users and organizations mapped to them,
  # plus users with one of the given email addresses (contacts not matched yet).
  def tickets_for_partners(partner_ids, emails)
    ids = partner_ids.map(&:to_s)
    user_ids = ExternalSync.where(source: OdooIntegration::Contacts.source('User'), object: 'User', source_id: ids).pluck(:o_id)
    org_ids  = ExternalSync.where(source: OdooIntegration::Contacts.source('Organization'), object: 'Organization', source_id: ids).pluck(:o_id)

    addresses = emails.map { |email| email.to_s.downcase.strip }.compact_blank
    user_ids |= User.where('LOWER(email) IN (?)', addresses).pluck(:id) if addresses.any?

    Ticket.where(customer_id: user_ids).or(Ticket.where(organization_id: org_ids)).pluck(:id)
  end

  def serialize_ticket(ticket)
    {
      id:         ticket.id,
      number:     ticket.number,
      title:      ticket.title,
      state:      ticket.state&.name,
      priority:   ticket.priority&.name,
      customer:   ticket.customer&.fullname,
      owner:      ticket.owner_id == 1 ? nil : ticket.owner&.fullname,
      created_at: ticket.created_at,
      updated_at: ticket.updated_at,
      url:        OdooIntegration.ticket_url(ticket),
    }
  end

  # Other open sessions reload the sidebar when the ticket changes.
  def touch_ticket(ticket)
    ticket.touch # rubocop:disable Rails/SkipsModelValidations
  end
end
