# Development

Everything runs on a local throwaway stack; production only ever sees a
finished `.zpm`.

## Local stack

`ddev start` brings up Zammad 7.3, Odoo 19 Community and Mailpit. DDEV is only
the orchestrator, the web container stays empty.

| Service | Purpose |
| ------- | ------- |
| `zammad-*` | Zammad from the official image plus node (`.ddev/Dockerfile.zammad`) |
| `odoo`, `odoo-postgresql` | Odoo 19; `odoo/` is mounted as extra addons path |
| `mailpit` | catches every outgoing mail |

- Zammad: <https://zammad-odoo.localhost>
- Odoo: <https://zammad-odoo.localhost:8069>

First start:

```bash
docker build -t zammad-with-node:7.3.0 --build-arg ZAMMAD_VERSION=7.3.0-0001 -f .ddev/Dockerfile.zammad .ddev
ddev start
bin/dev-setup                 # Zammad admin, Odoo database with demo data, API key
bin/dev-sync --install --assets
bin/dev-setup                 # once more: points the installed package at Odoo
```

Credentials of the stack are written to `tmp/dev-credentials` (ignored by git).
The demo customer `douglas.fletcher51@example.com` exists in both systems.

## Loop

```bash
bin/dev-sync            # copy Ruby files into the containers, restart
bin/dev-sync --assets   # also rebuild the frontend (CoffeeScript, Vue)
bin/dev-sync --install  # build a .zpm with a rising version and install it
```

Containers that DDEV recreates (config change, `ddev restart` after editing the
compose files) lose copied files: run `bin/dev-sync` again. Without the job class
the background worker stops on the first queued timesheet job.

Odoo modules: `docker exec ddev-zammad-odoo-odoo odoo -d odoo -u zammad_tickets
--stop-after-init --db_host=odoo-postgresql --db_user=odoo --db_password=odoo
--http-port=8079`, then restart the `odoo` container.

## Things worth knowing

- **Package migrations** are called as `ClassName.up`; the migration wraps the
  instance methods (see the file). Without it, Zammad records the migration as
  done without running it.
- **Upgrades** (`Package.install` with a higher version) remove the old files
  and write the new ones, but do not run down migrations: data stays.
- **ExternalSync** allows a `source_id` only once per `source`, therefore one
  source per object type (`Odoo::User`, `Odoo::Organization`,
  `Odoo::Ticket::TimeAccounting`).
- **Odoo JSON-2:** `POST /json/2/<model>/<method>` with `Authorization: bearer
  <key>` and `X-Odoo-Database`; arguments are keyword arguments (`ids`,
  `domain`, `fields`, `vals_list`, `vals`). Errors come as JSON with `message`.
- **Desktop view:** sidebar plugins are picked up by `import.meta.glob`, a new
  file in `TicketSidebar/plugins/` is enough. The plugin talks to the same REST
  endpoints as the classic interface.
- **Translations:** `i18n/odoo_integration.de-de.po` is read by Zammad's
  translation sync; only strings that Zammad does not translate already.

## Building the package

```bash
ruby bin/build-zpm 0.1.0
```

Writes `build/zammad_odoo-0.1.0.zpm` with every file listed in
`zammad_odoo.szpm`. A tag `vX.Y.Z` builds and attaches it on GitHub
(`.github/workflows/release.yml`), provided the version in the `.szpm` matches.

## Contributing and releases

Development happens in this repository; pull requests are welcome. Everything
here is public: code, comments, commit messages and docs in English, no
customer names, internal hostnames or internal ticket numbers.

A release: bump the version in `zammad_odoo.szpm`, add it to `CHANGELOG.md`,
push a tag `vX.Y.Z`. The workflow builds the `.zpm` and the zip of the Odoo
modules and attaches both to the release.

## Docker

See [DOCKER.md](DOCKER.md).
