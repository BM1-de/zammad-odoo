# Running the package on Docker

The official image ships precompiled assets and no node, so a package with
frontend code cannot be built inside it. Derive an image with node (as in
[`.ddev/Dockerfile.zammad`](../.ddev/Dockerfile.zammad)), install the package and compile:

```dockerfile
FROM ghcr.io/zammad/zammad:7.3.0-0001
USER root
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
 && curl -fsSL https://deb.nodesource.com/setup_24.x | bash - \
 && apt-get install -y --no-install-recommends nodejs && corepack enable \
 && rm -rf /var/lib/apt/lists/*
USER zammad
COPY zammad_odoo-0.1.0.zpm /opt/zammad/packages/install/
```

Zammad 7.3 installs packages from `packages/install` during `zammad-init`; the
assets then have to be compiled once in that image (`CI=true pnpm install
--frozen-lockfile && bundle exec rake assets:precompile`).

Two more things the installation does not tell you when they are missing:

- the package has to be installed in **every** Zammad container (railsserver,
  scheduler, websocket), not just one – the scheduler runs the timesheet jobs
- `public/assets` has to be shared between the railsserver and the nginx
  container, otherwise nginx keeps serving the old frontend
