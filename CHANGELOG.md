# Changelog

## 0.2.2 – 2026-11-30

- Hours in Odoo: a linked project counts with all its tasks; only when a task
  of that project is linked as well, just the linked tasks count. Before, only
  hours booked directly on the project without a task were counted

## 0.2.1 – 2026-11-30

- Links to Odoo records use `/web#model=…&id=…`, which Odoo forwards to the
  record: links into `/odoo/…` did not open a new tab in Chrome when clicked
  from Zammad

## 0.2.0 – 2026-11-30

- Update check: once a day the package looks for a newer release on GitHub;
  the admin package page (System → Packages) then shows "Update to x.y.z" next
  to the installed version, linked to the release. Can be switched off
- `zammad run rake odoo_integration:update` installs the latest release from
  GitHub and finalizes it; `OdooIntegration::UpdateCheck.install_latest`
  installs it without the build, e.g. right before a Zammad update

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
