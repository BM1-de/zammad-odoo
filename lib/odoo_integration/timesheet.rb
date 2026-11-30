# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

module OdooIntegration
  # Books Zammad time accounting entries as Odoo timesheet lines
  # (account.analytic.line), and reads the Odoo hours of a ticket's records.
  #
  # Target of a booking: the task chosen in the sidebar, otherwise the most
  # recently linked task, otherwise the most recently linked project. Employee:
  # the hr.employee whose work email or user login matches the agent's email.
  # Entries that cannot be booked yet (nothing linked, no employee, Odoo down)
  # are booked as soon as a record is linked, and retried every hour.
  class Timesheet
    OBJECT = 'Ticket::TimeAccounting'.freeze

    # Minutes per Zammad time unit, by the time_accounting_unit setting.
    UNIT_MINUTES = {
      'minute'  => 1,
      'quarter' => 15,
      'hour'    => 60,
      'day'     => 480,
    }.freeze

    # Only entries younger than this are retried automatically.
    RETRY_PERIOD = 90.days

    # Zammad → Odoo: needs Zammad's own time accounting. The setting is on
    # unless an admin switched it off.
    def self.enabled?
      OdooIntegration.enabled? &&
        Setting.get('time_accounting') == true &&
        ActiveModel::Type::Boolean.new.cast(OdooIntegration.config[:timesheet_sync]) != false
    end

    # Scheduler: books entries that are still missing in Odoo.
    def self.retry_pending
      return if !enabled?

      UserInfo.ensure_current_user_id do
        timesheet = new
        pending_scope.find_each do |entry|
          timesheet.push(entry)
        rescue Client::Error => e
          Rails.logger.warn "Odoo timesheet for time accounting #{entry.id} not booked: #{e.message}"
        end
      end
    end

    def self.pending_scope
      synced  = ExternalSync.where(source: source, object: OBJECT).select(:o_id)
      tickets = OdooReference.select(:ticket_id)
      bookable.where(ticket_id: tickets).where.not(id: synced).where(created_at: RETRY_PERIOD.ago..)
    end

    # Entries of the system user (imports, API without user) have no employee
    # in Odoo and are never booked.
    def self.bookable
      Ticket::TimeAccounting.where.not(created_by_id: 1)
    end

    def self.line_id(time_accounting_id)
      ExternalSync.find_by(source: source, object: OBJECT, o_id: time_accounting_id)&.source_id&.to_i
    end

    def self.source
      "Odoo::#{OBJECT}"
    end

    def self.hours(time_unit)
      configured = OdooIntegration.config[:timesheet_minutes_per_unit].to_s.tr(',', '.')
      minutes    = configured.present? ? configured.to_f : UNIT_MINUTES.fetch(Setting.get('time_accounting_unit').to_s, 1)
      (time_unit.to_d * minutes / 60).round(4).to_f
    end

    def initialize(client: Client.from_settings)
      @client = client
    end

    attr_reader :client

    # Creates or updates the Odoo line for one entry. Returns :created,
    # :updated, :no_target or :no_employee.
    def push(time_accounting)
      # The row lock keeps a job and the hourly retry from booking an entry twice.
      time_accounting.with_lock { push_locked(time_accounting) }
    end

    def push_locked(time_accounting)
      existing = self.class.line_id(time_accounting.id)
      if existing
        client.write('account.analytic.line', [existing], { 'unit_amount' => self.class.hours(time_accounting.time_unit) })
        return :updated
      end

      target = target_for(time_accounting.ticket)
      return :no_target if target.nil?

      employee_id = employee_for(User.find_by(id: time_accounting.created_by_id))
      return :no_employee if employee_id.nil?

      line_id = client.create('account.analytic.line', values(time_accounting, target, employee_id))
      ExternalSync.create!(source: self.class.source, source_id: line_id.to_s, object: OBJECT, o_id: time_accounting.id)
      :created
    end

    def remove(line_id)
      client.unlink('account.analytic.line', [line_id]) if line_id
    end

    # Pushes every entry of the ticket that is not in Odoo yet.
    def sync_ticket(ticket)
      results = self.class.bookable.where(ticket_id: ticket.id).order(:id).map do |entry|
        next :synced if self.class.line_id(entry.id)

        push(entry)
      end
      results.tally
    end

    # What the sidebar needs: where bookings go, and why some are not in Odoo.
    def status(ticket)
      return { enabled: false } if !self.class.enabled?

      target  = target_for(ticket)
      pending = self.class.bookable.where(ticket_id: ticket.id).where.not(id: ExternalSync.where(source: self.class.source, object: OBJECT).select(:o_id)).to_a

      problems = []
      if pending.any?
        if target.nil?
          problems << { reason: 'no_target' }
        else
          agents = User.where(id: pending.map(&:created_by_id).uniq).reject { |agent| employee_for(agent) }
          problems << { reason: 'no_employee', agents: agents.map(&:fullname) } if agents.any?
          problems << { reason: 'retry' } if agents.empty?
        end
      end

      { enabled: self.class.enabled?, target: target, pending: pending.size, problems: problems }
    end

    # { model:, id: } of the record bookings go to, or nil.
    def target_for(ticket)
      references = OdooReference.where(ticket_id: ticket.id)

      chosen = ticket.preferences.dig('odoo', 'timesheet_task_id').to_i
      return { model: 'project.task', id: chosen } if chosen.positive? && references.exists?(odoo_model: 'project.task', odoo_id: chosen)

      task = references.where(odoo_model: 'project.task').order(id: :desc).pick(:odoo_id)
      return { model: 'project.task', id: task } if task

      project = references.where(odoo_model: 'project.project').order(id: :desc).pick(:odoo_id)
      return { model: 'project.project', id: project } if project

      nil
    end

    # Odoo hours on the ticket's linked tasks, and those booked directly on its
    # linked projects; nil without Timesheets in Odoo or without links.
    def odoo_hours(ticket, lang: nil)
      references = OdooReference.where(ticket_id: ticket.id)
      tasks      = references.where(odoo_model: 'project.task').pluck(:odoo_id)
      projects   = references.where(odoo_model: 'project.project').pluck(:odoo_id)
      return nil if tasks.empty? && projects.empty?
      return nil if !timesheets_available?

      # A linked project counts with all its tasks, unless one of its tasks is
      # linked as well: then only the linked tasks count.
      if tasks.any? && projects.any?
        narrowed = client.read('project.task', tasks, fields: %w[project_id]).filter_map { |task| task['project_id'].is_a?(Array) ? task['project_id'][0] : nil }
        projects -= narrowed
      end

      conditions = []
      conditions << ['task_id', 'in', tasks] if tasks.any?
      conditions << ['project_id', 'in', projects] if projects.any?
      domain = (['|'] * (conditions.size - 1)) + conditions

      context = lang ? { lang: lang } : {}
      all     = client.search_read('account.analytic.line', domain: domain, fields: %w[unit_amount], context: context)
      latest  = client.search_read('account.analytic.line', domain: domain, fields: %w[date employee_id unit_amount name task_id project_id],
                                                            order: 'date desc, id desc', limit: 10, context: context)
      from_zammad = ExternalSync.where(source: self.class.source, object: OBJECT, source_id: latest.map { |line| line['id'].to_s }).pluck(:source_id).map(&:to_i)

      {
        total: OdooIntegration.format_hours(all.sum { |line| line['unit_amount'].to_f }, lang),
        count: all.size,
        lines: latest.map do |line|
          {
            date:        OdooIntegration.format_date(line['date'], lang),
            employee:    line['employee_id'].is_a?(Array) ? line['employee_id'][1] : nil,
            hours:       OdooIntegration.format_hours(line['unit_amount'], lang),
            description: line['name'].presence,
            record:      (line['task_id'].is_a?(Array) ? line['task_id'] : line['project_id']).then { |value| value.is_a?(Array) ? value[1] : nil },
            from_zammad: from_zammad.include?(line['id']),
          }
        end,
      }
    end

    def timesheets_available?
      client.fields_get('account.analytic.line').key?('task_id')
    rescue Client::Error
      false
    end

    def employee_for(user)
      return nil if user.nil? || user.email.blank?

      cache_key = ['odoo_integration', 'employee', client.endpoint, user.email.downcase].join(':')
      Rails.cache.fetch(cache_key, expires_in: 1.hour, skip_nil: true) do
        email = user.email.strip
        rows  = client.search_read('hr.employee', domain: [['work_email', '=ilike', email]], fields: ['id'], limit: 1)
        rows  = client.search_read('hr.employee', domain: [['user_id.login', '=ilike', email]], fields: ['id'], limit: 1) if rows.empty?
        rows.first&.dig('id')
      end
    end

    private

    def values(time_accounting, target, employee_id)
      ticket = time_accounting.ticket
      date   = time_accounting.created_at.in_time_zone(Setting.get('timezone_default').presence || 'UTC').to_date

      values = {
        'employee_id' => employee_id,
        'unit_amount' => self.class.hours(time_accounting.time_unit),
        'date'        => date.iso8601,
        'name'        => description(ticket, time_accounting),
      }

      if target[:model] == 'project.task'
        project = client.read('project.task', [target[:id]], fields: ['project_id']).first&.dig('project_id')
        values.merge('task_id' => target[:id], 'project_id' => project.is_a?(Array) ? project[0] : nil)
      else
        values.merge('project_id' => target[:id])
      end
    end

    def description(ticket, time_accounting)
      type = time_accounting.type&.name
      [OdooIntegration.ticket_label(ticket), type].compact_blank.join(' – ')
    end
  end
end
