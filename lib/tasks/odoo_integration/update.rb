# Copyright (C) 2026 BM1 Baumgärtner Marketing GmbH
# SPDX-License-Identifier: AGPL-3.0-or-later

require 'tasks/zammad/package_command'
require 'tasks/zammad/package/post_install'

module Tasks
  module OdooIntegration
    # zammad run rake odoo_integration:update
    class Update < Tasks::Zammad::PackageCommand
      def self.description
        'Installs the latest OdooIntegration release from GitHub, runs its migrations and compiles the assets.'
      end

      def self.task_handler
        abort_in_container_environment!
        return if !::OdooIntegration::UpdateCheck.install_latest

        # pnpm aborts without a terminal otherwise.
        ENV['CI'] ||= 'true'
        Tasks::Zammad::Package::PostInstall.task_handler
        puts 'Done. Restart Zammad now, e.g. systemctl restart zammad'
      end
    end
  end
end
