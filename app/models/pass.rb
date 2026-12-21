class Pass
  class Refused < StandardError; end

  SCHEME = "Pass".freeze
  PRESENTED = /\APass (\S+)\z/

  OPENS = {
    "GET" => [ "xixo:catalog:read", %r{\A/(?:references/\d{1,18}/(?:content|stream)|feeds/\d{1,18}/content|episodes/\d{1,18}/audio)\z} ],
    "POST" => [ "xixo:catalog:write", %r{\A/(?:uploads|share)\z} ]
  }.freeze

  CARRIED = %w[iss sub aud client_id tenant exp].freeze

  class << self
    def presented(request)
      request.authorization.to_s[PRESENTED, 1]
    end

    def issue(grant, method:, path:)
      scope, opens = OPENS[method.to_s]
      raise Refused, "a pass does not open #{method} #{path}" unless opens&.match?(path.to_s)

      grant.claims.permit!(scope)
      claims = grant.claims.to_h.slice(*CARRIED).merge("scope" => scope)

      verifier.generate([ grant.tenant.id, method.to_s, path.to_s, claims ], expires_at: grant.expires_at)
    end

    def claims(presented, tenant:, request:)
      held, method, path, claims = verifier.verified(presented.to_s)
      asked = request.head? ? "GET" : request.request_method

      unless claims && held == tenant.id && method == asked && path == request.path
        raise Masks::Client::InvalidToken.new("that pass has expired or opens something else")
      end

      Masks::Client::Claims.new(claims)
    end

    private

      def verifier
        Rails.application.message_verifier("pass")
      end
  end
end
