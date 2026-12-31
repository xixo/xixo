ENV["RAILS_ENV"] = "test"
ENV["XIXO_PUBLIC_ORIGIN"] = "https://%{subdomain}.founded.test"
ENV["XIXO_HOST_SUFFIX"] = "founded.test"
%w[MASKS_ISSUER_TEMPLATE XIXO_TENANT XIXO_TENANTS].each { |name| ENV.delete(name) }

require_relative "../../config/environment"

primary, masks = %w[primary masks].map { |name| ActiveRecord::Base.configurations.configs_for(env_name: "test", name: name) }
ActiveRecord::Tasks::DatabaseTasks.create(masks)
ActiveRecord::Tasks::DatabaseTasks.purge(masks)
ActiveRecord::Base.establish_connection(masks)
ActiveRecord::Migration.verbose = false
ActiveRecord::Base.connection_pool.migration_context.migrate
ActiveRecord::Base.establish_connection(primary)

require "rails/test_help"
require_relative "../support/offline"
require_relative "../support/fake_search_engine"

SearchIndex.define_singleton_method(:client) { @client ||= FakeSearchEngine.new }

class FoundedTest < ActionDispatch::IntegrationTest
  setup do
    https!
    Masks::Client.registry.clear!
  end

  teardown do
    Tenant.clear!
    Masks::Server::Tenancy.clear!
  end

  def at(subdomain)
    host! "#{subdomain}.founded.test"
  end

  def masks_tenant(subdomain)
    Masks::Server::Tenant.find_by(subdomain: subdomain)
  end

  def issuer
    get "/id/.well-known/openid-configuration"

    response.parsed_body["issuer"]
  end
end
