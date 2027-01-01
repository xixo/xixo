class Tenant < ApplicationRecord
  BRAND = "#4a4be2".freeze
  class Unconfigured < Masks::Client::Error; end
  class Refused < StandardError; end

  class Exposed < StandardError
    def initialize(role)
      super(
        "this server connects to Postgres as #{role || 'a role it cannot read back'}, which sees " \
        "through row-level security. Every tenant_isolation policy on the database is decorative " \
        "while it does, and the only thing left between one tenant and another's items, resources " \
        "and grants is a default scope in Ruby. Connect as a role holding neither SUPERUSER nor " \
        "BYPASSRLS."
      )
    end
  end

  RESERVED = %w[admin api app assets auth cdn docs help id login mail static status support www].freeze

  encrypts :client_secret
  encrypts :registration_access_token

  has_many :feeds, dependent: :destroy
  has_many :resources, dependent: :destroy

  validates :subdomain, presence: true, uniqueness: true,
                        format: { with: /\A[a-z0-9][a-z0-9-]*\z/ }
  validates :subdomain, exclusion: { in: ->(_) { reserved }, message: "is a reserved name" },
                        on: :create, unless: -> { self.class.declared.include?(subdomain) }
  validates :name, presence: true

  after_create_commit { SearchIndex.create_alias!(self) }

  scope :serving, -> { where(closing_at: nil) }
  scope :closing, -> { where.not(closing_at: nil) }

  def closable?
    self.class.declared.exclude?(subdomain)
  end

  def close!
    raise Refused, "#{subdomain} is declared by this server, so only whoever runs it removes it" unless closable?

    update!(closing_at: Time.current) if closing_at.nil?
    EraseTenantJob.perform_later(id)
    self
  end

  def connection
    self.class.shared? ? MasksConnection.held : self
  end

  def connected?
    held = connection

    held.client_id.present? && held.client_secret.present?
  end

  def masks_credentials
    held = connection

    return nil unless held.client_id.present? && held.client_secret.present?

    {
      client_id: held.client_id,
      client_secret: held.client_secret,
      registration_access_token: held.registration_access_token,
      registration_client_uri: held.registration_client_uri
    }
  end

  def issuer
    self.class.issuer_for(subdomain)
  end

  def origin
    self.class.origin_for(subdomain)
  end

  def disconnect!
    connection.update!(
      client_id: nil, client_secret: nil,
      registration_access_token: nil, registration_client_uri: nil,
      connected_at: nil
    )
    update!(administered_at: nil)
  end

  def administered?
    administered_at.present?
  end

  def administered!
    update_columns(administered_at: Time.current) unless administered?
  end

  def connect!(registration)
    connection.update!(
      client_id: registration.client_id,
      client_secret: registration.client_secret,
      registration_access_token: registration.access_token,
      registration_client_uri: registration.uri,
      connected_at: Time.current
    )
  end

  DEVICE_GRANT = Masks::Client::Device::GRANT_TYPE

  def grants_devices!
    registration = Masks::Client::Registration.held(issuer, masks_credentials)
    raise Unconfigured, "this xixo is not connected to masks yet" if registration.nil?

    held = Array(registration.read["grant_types"]).map(&:to_s)
    return true if held.include?(DEVICE_GRANT)

    Array(registration.update(grant_types: held | [ DEVICE_GRANT ]).metadata["grant_types"]).include?(DEVICE_GRANT)
  end

  class TenancyConflict < StandardError
    def initialize(message = "XIXO_TENANT and XIXO_TENANTS are both set; declare one or the other")
      super
    end
  end

  class << self
    def pinned
      Rails.configuration.xixo.tenant
    end

    def declared
      return Rails.configuration.xixo.tenants unless pinned
      raise TenancyConflict if Rails.configuration.xixo.tenants.any?

      [ pinned ]
    end

    def declare!
      declared.map do |subdomain|
        find_by(subdomain: subdomain) || create!(subdomain: subdomain, name: subdomain.titleize)
      end
    end

    def found!(subdomain, name: nil)
      tenant = find_by(subdomain: subdomain) || create!(subdomain: subdomain, name: name.presence || subdomain.titleize)

      raise Refused, "#{subdomain} is being deleted. Create it again once it is gone." if tenant.closing_at

      EmbeddedIssuer.found!(tenant) if EmbeddedIssuer.on?

      switch(tenant) do
        Resource::Defaults.offer!(tenant)
        Resource.declare!
      end

      tenant
    end

    def reserved
      RESERVED | [ ENV["XIXO_HOST_SUFFIX"].to_s.split(".").first ].compact
    end

    def shared?
      template = ENV["MASKS_ISSUER_TEMPLATE"].presence

      pinned.nil? && template.present? && template.exclude?("%{subdomain}")
    end

    def front_door
      template = ENV["XIXO_PUBLIC_ORIGIN"].to_s

      return nil unless shared? && template.include?("://%{subdomain}.")

      template.sub("%{subdomain}.", "")
    end

    def service_name
      held = front_door

      held ? URI.parse(held).host : "xixo"
    end

    def front_door?(host)
      held = front_door

      held.present? && URI.parse(held).host.to_s.casecmp?(host.to_s)
    rescue URI::InvalidURIError
      false
    end

    def connection_at(host)
      return MasksConnection.held if front_door?(host)

      resolve(host)&.connection
    end

    def credentials_at(host)
      return resolve(host)&.masks_credentials unless front_door?(host)

      held = MasksConnection.held

      return nil unless held.client_id.present? && held.client_secret.present?

      { client_id: held.client_id, client_secret: held.client_secret,
        registration_access_token: held.registration_access_token, registration_client_uri: held.registration_client_uri }
    end

    def connect_at!(host, registration)
      return resolve!(host).connect!(registration) unless front_door?(host)

      MasksConnection.held.update!(
        client_id: registration.client_id, client_secret: registration.client_secret,
        registration_access_token: registration.access_token, registration_client_uri: registration.uri,
        connected_at: Time.current
      )
    end

    def manages?(_request, masked)
      !shared? && masked&.privilege?(:admin) == true
    end

    def resolve(host)
      tenant = serving.find_by(subdomain: subdomain_for(host))

      tenant if tenant && served_at?(tenant, host)
    end

    def served_at?(tenant, host)
      template = ENV["XIXO_PUBLIC_ORIGIN"].presence

      return true if pinned || template.nil?

      URI.parse(format(template, subdomain: tenant.subdomain)).host.to_s.casecmp?(host.to_s)
    rescue URI::InvalidURIError
      false
    end

    def subdomain_for(host)
      return nil if front_door?(host)

      pinned || host.to_s.split(".").first
    end

    def resolve!(host)
      resolve(host) || raise(Unconfigured, "no tenant is served at #{host}")
    end

    def origin(request)
      return request.base_url if ENV["XIXO_PUBLIC_ORIGIN"].blank?
      return front_door if front_door?(request.host)

      origin_for(subdomain_for(request.host))
    end

    def origin_for(subdomain)
      override = ENV["XIXO_PUBLIC_ORIGIN"].presence
      raise Unconfigured, "XIXO_PUBLIC_ORIGIN is not set, so #{subdomain} has no address outside a request" if override.nil?

      format(override, subdomain: subdomain)
    end

    def resource_url(request)
      "#{origin(request)}/mcp"
    end

    def issuer_url(request)
      return EmbeddedIssuer.url(origin(request)) if EmbeddedIssuer.on?

      issuer_for(subdomain_for(request.host) || lone&.subdomain)
    end

    def storage_origins(request)
      tenant = resolve(request.host) or return []

      Rails.cache.fetch("tenants/#{tenant.id}/storage-origins", expires_in: 1.minute) do
        switch(tenant) { Resource::S3.active.select(&:direct?).map(&:origin).uniq }
      end
    end

    def issuer_origin(request)
      Masks::Client::Nonces.origin(issuer_url(request))
    end

    def issuer_for(subdomain)
      return EmbeddedIssuer.url(origin_for(subdomain)) if EmbeddedIssuer.on?

      template = ENV["MASKS_ISSUER_TEMPLATE"].presence
      raise Unconfigured, "MASKS_ISSUER_TEMPLATE is not set" if template.nil?

      format(template, subdomain: subdomain)
    end

    def redirect_url(request)
      "#{origin(request)}#{Masks::Rails::Engine.routes.url_helpers.callback_path}"
    end

    def isolated!
      return true if @isolated

      held = role_privileges

      raise Exposed, held&.fetch("rolname", nil) unless held && held["bypasses"] == false

      @isolated = true
    end

    def role_privileges
      connection.select_one(<<~SQL)
        SELECT rolname, rolsuper OR rolbypassrls AS bypasses
        FROM pg_roles WHERE rolname = current_user
      SQL
    end

    def switch(tenant)
      raise ArgumentError, "no tenant" if tenant.nil?

      isolated!

      return within_connection(tenant) { yield tenant } if Current.tenant&.id == tenant.id

      held = Current.tenant

      enter(tenant)

      begin
        yield tenant
      rescue StandardError => e
        ProblemReport.belongs!(e, tenant)
        raise
      ensure
        enter(held)
      end
    end

    def every
      serving.find_each do |tenant|
        switch(tenant) { yield tenant }
      rescue StandardError => e
        Rails.logger.warn("#{tenant.subdomain} failed its turn: #{e.class}: #{e.message.truncate(200)}")
        Rails.error.report(e, handled: true, context: { tenant: tenant.subdomain })
      end
    end

    def lone
      held = limit(2).to_a
      held.first if held.one?
    end

    def lone? = lone.present?

    def clear!
      enter(nil)
    end

    private

      def enter(tenant)
        Current.tenant = tenant
        isolate(tenant)
      end

      def within_connection(tenant)
        return yield if connection.instance_variable_get(:@xixo_tenant_id) == tenant.id

        begin
          isolate(tenant)
          yield
        ensure
          isolate(nil)
        end
      end

      def isolate(tenant)
        held = connection

        held.exec_query(
          "SELECT set_config($1, $2, false)", "tenant",
          [ TenantIsolation::SETTING, tenant&.id.to_s ]
        )

        held.instance_variable_set(:@xixo_tenant_id, tenant&.id)
        held.clear_query_cache
      rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionFailed
        nil
      end
  end
end
