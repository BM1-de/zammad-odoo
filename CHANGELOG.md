# Changelog

## 0.1.1 – 2026-11-30

- Works with an Odoo API user without administrator rights: available Odoo
  apps are detected by asking the models themselves instead of `ir.model`
- Hourly jobs no longer switch themselves off during installation; a
  migration switches on jobs that 0.1.0 had switched off

## 0.1.0 – 2026-11-30

First version.

- Zammad package `OdooIntegration`: Odoo contact in the ticket sidebar, linked
  projects, tasks, quotations/orders and invoices, Odoo task from a ticket,
  hours booked in Odoo shown in the ticket, accounted time booked automatically
  as Odoo timesheet (with hourly retry), optional hourly contact sync; classic
  interface and desktop view; English and German
- Odoo modules `zammad_tickets`, `zammad_tickets_project`, `zammad_tickets_sale`,
  `zammad_tickets_account`: smart button with the Zammad tickets of a contact or
  record
