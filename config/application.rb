require_relative "boot"

require "rails/all"

Bundler.require(*Rails.groups)

require_relative "../lib/tenancy/middleware"
require_relative "../lib/switch"
require_relative "../lib/embedded_issuer"
require_relative "../lib/browser_access"
require_relative "../lib/public_cache"

require "masks/server" if EmbeddedIssuer.chosen?

Switch.check!

module Xixo
  class Application < Rails::Application
    config.active_record.query_log_tags_enabled = true
    config.active_record.query_log_tags = [
      :application, :controller, :action, :job,
      current_graphql_operation: -> { GraphQL::Current.operation_name },
      current_graphql_field: -> { GraphQL::Current.field&.path },
      current_dataloader_source: -> { GraphQL::Current.dataloader_source_class }
    ]
    config.load_defaults 8.1

    config.autoload_lib(ignore: %w[assets tasks tenancy switch.rb embedded_issuer.rb browser_access.rb public_cache.rb])

    config.middleware.use Tenancy::Middleware
    config.middleware.insert_before Tenancy::Middleware, BrowserAccess
    config.middleware.insert_before ActionDispatch::Static, PublicCache

    config.active_record.schema_format = :sql

    config.active_storage.variant_processor = :disabled
    config.active_storage.draw_routes = false
    config.active_storage.analyzers = []
    config.active_storage.previewers = []

    config.active_job.queue_adapter = :solid_queue
    config.solid_queue.connects_to = { database: { writing: :queue } }

    config.xixo = ActiveSupport::OrderedOptions.new
    config.xixo.tenant = ENV["XIXO_TENANT"].presence
    config.xixo.tenants = ENV["XIXO_TENANTS"].to_s.split(/[\s,]+/).reject(&:empty?)
    config.xixo.mcp_limit = ENV.fetch("XIXO_MCP_LIMIT", 120).to_i
    config.xixo.run_budget = ENV.fetch("XIXO_RUN_BUDGET", 20).to_i
    config.xixo.audit_retention = ENV.fetch("XIXO_AUDIT_RETENTION_DAYS", 90).to_i.days
    config.xixo.run_retention = ENV.fetch("XIXO_RUN_RETENTION_DAYS", 14).to_i.days
    config.xixo.run_deadline = ENV.fetch("XIXO_RUN_DEADLINE_HOURS", 6).to_i.hours
    config.xixo.embedded = EmbeddedIssuer.chosen?

    if config.xixo.embedded
      config.masks.mode = :engine
      config.masks.database = :masks
      config.masks.tenant = config.xixo.tenant
      config.masks.tenants = config.xixo.tenants
      config.masks.claiming = false
      config.masks.themes_path = File.expand_path("masks", __dir__)
      config.masks.public_origin_template = EmbeddedIssuer.template(ENV["XIXO_PUBLIC_ORIGIN"])
    end

    config.active_record.encryption.primary_key = ENV["ENCRYPTION_PRIMARY_KEY"]
    config.active_record.encryption.deterministic_key = ENV["ENCRYPTION_DETERMINISTIC_KEY"]
    config.active_record.encryption.key_derivation_salt = ENV["ENCRYPTION_KEY_DERIVATION_SALT"]

    if ENV["PG_BIN_PATH"].present?
      ENV["PATH"] = "#{ENV['PG_BIN_PATH']}:#{ENV['PATH']}"
    end
  end
end
