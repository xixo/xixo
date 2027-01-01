module EmbeddedIssuer
  PATH = "/id".freeze

  module_function

  def chosen?
    return @chosen if defined?(@chosen)

    @chosen = ENV["MASKS_ISSUER_TEMPLATE"].blank?
  end

  def on?
    Rails.configuration.xixo.embedded
  end

  PRUNED_BY_XIXO = %w[prune_queue].freeze

  def schedule
    on? ? JSON.generate(Masks::Server::Recurring.tasks.except(*PRUNED_BY_XIXO)) : "{}"
  end

  def processes
    on? ? 1 : 0
  end

  def migrations
    File.join(Gem.loaded_specs.fetch("masks").full_gem_path, "db/migrate")
  end

  def found!(tenant)
    held = Masks::Server::Tenant

    (held.active.find_by(subdomain: tenant.subdomain) || held.create!(subdomain: tenant.subdomain, name: tenant.name)).tap { |found| brand!(found) }
  end

  def forget!(tenant)
    held = Masks::Server::Tenant.find_by(subdomain: tenant.subdomain)

    return if held.nil?

    Masks::Server::Tenancy.switch(held) do
      Tenant::Rows.new(Masks::Server::ApplicationRecord.connection, held.id, named: "the built-in masks of #{tenant.subdomain}").delete!
    end
    held.delete
  end

  def brand!(held)
    colors = %w[accent_color background_color].select { |name| held[name].blank? }

    held.update!(colors.index_with { Tenant::BRAND }) if colors.any?
    Masks::Server::Tenancy.switch(held) { Masks::Server::TenantLogo.store!(held, Rails.root.join("public/icon-192.png").binread) } if held.logo_digest.blank?
  end

  def url(origin)
    "#{origin.chomp('/')}#{PATH}"
  end

  def template(origin)
    origin.presence && url(origin)
  end

  def serves?(uri)
    return false unless uri.path == PATH || uri.path.start_with?("#{PATH}/")
    return Rails.env.local? if ENV["XIXO_PUBLIC_ORIGIN"].blank?

    Masks::Client::Nonces.origin(Tenant.origin_for(Tenant.subdomain_for(uri.host)).chomp("/")) == Masks::Client::Nonces.origin(uri)
  end

  def call(env)
    Rails.application.executor.wrap do
      status, headers, body = engine(env.merge("SCRIPT_NAME" => PATH, "PATH_INFO" => env["PATH_INFO"].delete_prefix(PATH)))

      [ status, headers, body.to_enum(:each).to_a ]
    ensure
      body.close if body.respond_to?(:close)
    end
  end

  def engine(env)
    Masks::Server::Engine.call(Rails.application.env_config.merge(env))
  end
end
