# Zammad ↔ Odoo

Connects the [Zammad](https://zammad.org) helpdesk with [Odoo](https://www.odoo.com)
(Community or Enterprise, version 19 and later).

**In Zammad** (package `OdooIntegration`), in the ticket sidebar "Odoo":

- the **Odoo contact** of the customer and their company, matched by email
  address, with phone number and a link to Odoo
- **linked Odoo records**: projects, tasks, quotations/orders and invoices –
  search them (by default only those of the ticket's customer) or paste a link
  copied from Odoo; status, amounts, assignees and dates come live from Odoo,
  labelled in the agent's language
- **create an Odoo task** from the ticket: title, link back to the ticket and
  the first customer message, customer and agent filled in, linked right away
- **hours in Odoo**: the hours booked on a linked project, all its tasks
  included – or, once a task of it is linked, only on the linked tasks; also
  those entered in Odoo itself, e.g. by people who do not use Zammad's time
  accounting
- **timesheets from Zammad**: if Zammad's time accounting is on, every
  accounted time is booked automatically as Odoo timesheet line – on the task
  chosen in the sidebar, otherwise the most recently linked task, otherwise
  the most recently linked project – for the Odoo employee with the agent's
  email address. Time accounted before anything is linked follows as soon as
  something is linked; failed bookings are retried every hour. Changes and
  deletions follow; deleting a whole ticket leaves the Odoo hours in place
- **contact data from Odoo** (optional, hourly): phone numbers and
  organizations of matching users, missing organizations for Odoo customer
  companies; names and email addresses are never changed, no field is emptied

Works in the classic Zammad interface and in the new desktop view.

**In Odoo** (modules in [`odoo/`](odoo/)), a smart button *Tickets* on contacts,
projects, tasks, quotations/orders and invoices lists the Zammad tickets of the
contact or linked to the record, read live from Zammad.

## What it looks like

The sidebar *Odoo* in a ticket: contact, linked task and orders, hours in Odoo.

![Ticket sidebar in the classic Zammad interface](docs/screenshot-sidebar.jpg)

The same in the new desktop view, with hours entered directly in Odoo:

![Ticket sidebar in the Zammad desktop view](docs/screenshot-desktop.jpg)

And the other way round, the Zammad tickets of a company in Odoo:

![Zammad tickets of a contact in Odoo](docs/screenshot-odoo.png)

## Requirements

- Zammad 7.3 or later (tested with 7.3)
- Odoo 19 or later; Zammad uses Odoo's JSON-2 API with an API key
- Odoo apps used if installed: Contacts, Project, Sales, Invoicing, Timesheets

## Installation in Zammad

Download `zammad_odoo-<version>.zpm` from the
[releases](https://github.com/BM1-de/zammad-odoo/releases) – every version tag
builds it there automatically – install it, run the post-install step,
restart Zammad:

```bash
zammad run rake zammad:package:install /path/to/zammad_odoo-0.2.2.zpm
zammad run rake zammad:package:post_install
systemctl restart zammad
```

`post_install` runs the package migration and compiles the frontend, which
takes a few minutes; Zammad is not available meanwhile. If `pnpm install`
aborts without a terminal, prefix the commands with `CI=true`.

The `.zpm` can also be uploaded in Zammad under *Admin → System → Packages*;
the last two commands still have to run on the server. To build it from source
instead: `ruby bin/build-zpm 0.2.2`.

**Docker:** packages with frontend code need an image that can compile assets,
see [docs/DOCKER.md](docs/DOCKER.md).

**Updates:** once a day the package asks GitHub for the latest release. If it
is newer, *Admin → System → Packages* shows *Update to x.y.z* next to the
installed version, linked to the release. To install it:

```bash
zammad run rake odoo_integration:update
systemctl restart zammad
```

The task downloads the release, installs it and runs `post_install`; when the
package is up to date it does nothing. To pick up a new release together with a
Zammad update and compile the assets only once, install it first without the
build – `zammad run rails r "OdooIntegration::UpdateCheck.install_latest"` – and
let the Zammad update do the rest; an apt `DPkg::Pre-Install-Pkgs` hook can run
that line whenever a `zammad_*.deb` is installed. To switch the daily check off:
`zammad run rails r "Setting.set('odoo_integration_update_check', false)"`

**Odoo modules:** each release also carries `zammad_odoo-odoo-modules-<version>.zip`
with the modules from [`odoo/`](odoo/).

## Setup

1. In Odoo, create an **API key** for the user Zammad should act as
   (*Preferences → Account Security → New API Key*). Zammad sees and changes
   what this user may see and change: contacts, projects and tasks, sales,
   invoices, timesheets of all employees.
2. In Zammad, open *Admin → Integrations → Odoo*: Odoo URL, database (only if
   the server hosts several), API key. *Save* checks the connection first.
3. Switch the integration on. Optionally enable contact sync; booking time
   from Zammad is on by default and only active while Zammad's time
   accounting is on.

Agents are matched to Odoo employees by email address (`hr.employee` work email
or the login of the linked Odoo user). Zammad time units are converted with the
time accounting unit setting (minute, quarter hour, hour, day); for a custom
unit, enter minutes per unit.

**Odoo:** copy `odoo/zammad_tickets*` into your addons path and install
*Zammad Tickets*; the project, sales and invoicing parts install themselves when
those apps are present. Under *Settings → General Settings → Integrations →
Zammad* enter the Zammad URL and the API token of a Zammad agent
(*Profile → Token Access*, permission `ticket.agent`). Odoo shows the tickets
this agent may see.

## Data and privacy

- Links between tickets and Odoo records are stored in Zammad (table
  `odoo_references`), contact matches in Zammad's `external_syncs`.
- Odoo data shown in the sidebar is read live and not stored in Zammad.
- Ticket titles, numbers, states, customers and owners are sent to Odoo only
  when someone in Odoo opens a ticket list.
- The Odoo API key is stored in the Zammad setting `odoo_config` and masked in
  the admin interface; the Zammad token in an Odoo system parameter.
- The daily update check sends a request without any data to
  `api.github.com`; GitHub sees the server's IP address.

## License

[GNU AGPL v3](LICENSE) or later. Zammad is a trademark of Zammad GmbH, Odoo a
trademark of Odoo S.A.; this project is independent and not affiliated with
either.

<!-- bm1-verweise:start -->

## More from BM1

| Project | Purpose |
| ------- | ------- |
| [Zammad Scheduled Send](https://github.com/BM1-de/zammad-scheduled-send) | Write a ticket reply now, let Zammad send it later |
| [Zammad MCP server](https://github.com/BM1-de/zammad-mcp) | Shared drafts and replies in Zammad for AI assistants |
| [Timesheets for Odoo (macOS)](https://github.com/BM1-de/timesheets-for-odoo) | Menu bar app for timesheets and attendance |
| [Timesheets for Odoo (Windows)](https://github.com/BM1-de/timesheets-for-odoo-windows) | Tray app for timesheets and attendance |
| [Timesheet on the invoice](https://github.com/BM1-de/odoo-timesheet-invoice) | Invoiced timesheet lines on the Odoo invoice, summed per task |

## About BM1

<a href="https://bm1.de"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/bm1/logo-bm1-negativ.svg"><img src="docs/bm1/logo-bm1.svg" alt="BM1" width="180"></picture></a>

Built and maintained by [BM1](https://bm1.de), Baumgärtner Marketing GmbH from
Bayreuth, Germany: an agency for [websites](https://bm1.de/websites/),
[web development](https://bm1.de/webentwicklung/), [SEO](https://bm1.de/seo/)
and [custom digital solutions](https://bm1.de/digitale-spezial-themen/). We
work with Zammad and Odoo every day and build what we miss there. If you need
help with Zammad, Odoo, a website or an integration nobody offers off the
shelf: [talk to us](https://bm1.de/kontakt/).

<!-- bm1-verweise:end -->
