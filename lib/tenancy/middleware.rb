module Tenancy
  class Middleware
    UNSERVED = "Unknown tenant".freeze
    TENANTLESS = %w[/up].freeze
    FRONT_DOOR = %r{\A/(?:auth(?:/.*)?|xixos|\.well-known/(?:xixo|oauth-protected-resource(?:/mcp)?))?\z}

    def initialize(app)
      @app = app
    end

    def call(env)
      request = ActionDispatch::Request.new(env)

      return @app.call(env) if TENANTLESS.include?(request.path)

      tenant = Tenant.resolve(request.host)

      return (FRONT_DOOR.match?(request.path) && Tenant.front_door?(request.host) ? @app.call(env) : unserved) if tenant.nil?

      status, headers, body = Tenant.switch(tenant) { @app.call(env) }

      [ status, headers, Within.around(body, tenant) ]
    end

    class Within
      def self.around(body, tenant)
        return body if body.respond_to?(:to_ary) || body.respond_to?(:to_path) || !body.respond_to?(:each)

        new(body, tenant)
      end

      def initialize(body, tenant)
        @body = body
        @tenant = tenant
      end

      def each(&)
        Tenant.switch(@tenant) { @body.each(&) }
      end

      def close
        Tenant.switch(@tenant) { @body.close } if @body.respond_to?(:close)
      end
    end

    private

      def unserved
        [
          404,
          { "content-type" => "text/plain; charset=utf-8", "cache-control" => "no-store" },
          [ UNSERVED ]
        ]
      end
  end
end
