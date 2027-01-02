class FrontDoorController < ActionController::Base
  include Masks::Rails::Authentication
  include Masks::Rails::ProtectedResource

  allow_browser versions: :modern
  layout "front_door"

  rate_limit to: 10, within: 1.minute, by: -> { request.remote_ip }, only: :create,
             with: -> { presented? ? render(json: { error: "slow_down" }, status: :too_many_requests) : head(:too_many_requests) }

  def show
    keep(:founding_code, params[:code]) if params[:code].present? && Founding.on?

    return redirect_to(masks.handshake_path) unless masks.configured?
    return render(:welcome) unless masks.authenticated?
    return found(name: cookies.signed[:founding_name], code: cookies.signed[:founding_code]) if cookies.signed[:founding_name].present?

    list

    only, another = @listing.tenants

    if only && another.nil? && @listing.invitations.empty? && params[:all].blank? && invited_code.blank?
      return redirect_to(only.url, allow_other_host: true)
    end

    render :show
  rescue Masks::Client::Unavailable
    head :service_unavailable
  rescue Masks::Client::Error
    masks.forget
    render :welcome
  end

  def create
    return head(:not_found) unless Founding.on?
    return found(name: params[:name], code: params[:code]) if presented? || masks.authenticated?

    Founding.new(owner: nil, key: params[:name], code: params[:code], session: nil).check!
    keep(:founding_code, params[:code])
    keep(:founding_name, params[:name])

    redirect_to masks_login_url, allow_other_host: true
  rescue Founding::Refused => refusal
    @refused = Founding.told(refusal)
    render :welcome, status: :unprocessable_content
  end

  def resource
    expires_in 5.minutes, public: true
    render json: { resource: "#{request.base_url}/mcp", authorization_servers: [ Tenant.issuer_url(request) ],
                   scopes_supported: Grant::SCOPES, scope_descriptions: Grant::OFFERED }
  end

  def service
    expires_in 5.minutes, public: true
    render json: { issuer: Tenant.issuer_url(request), tenant_origin: ENV["XIXO_PUBLIC_ORIGIN"].sub("%{subdomain}", "{tenant}"),
                   resource: "#{request.base_url}/mcp", scopes_supported: Grant::SCOPES,
                   founding: Founding.mode, founding_endpoint: ("#{request.base_url}/xixos" if Founding.on?) }.compact
  end

  private

    def list
      @person = masked
      @listing = FrontDoor.new(masks)
    end

    def found(name:, code:)
      cookies.delete(:founding_name)

      owner = founder
      return head(:unauthorized) if owner.nil?

      founding = Founding.new(owner: owner, key: name, code: code, session: masks.session).create!
      cookies.delete(:founding_code)

      if presented?
        render json: { key: founding.key, name: founding.name, url: founding.tenant.origin }, status: :created
      else
        redirect_to "#{founding.tenant.origin}#{Masks::Rails::Engine.routes.url_helpers.start_path}", allow_other_host: true
      end
    rescue Founding::Refused => refusal
      if presented?
        render json: { error: refusal.message, error_description: Founding.told(refusal), field: refusal.field }.compact,
               status: :unprocessable_content
      else
        @refused = Founding.told(refusal)
        @named = name
        list
        render :show, status: :unprocessable_content
      end
    end

    def keep(name, value)
      cookies.signed[name] = { value: value.to_s.strip.first(32), expires: 1.hour, httponly: true, same_site: :lax, secure: request.ssl? }
    end

    def invited_code
      params[:code].presence || cookies.signed[:founding_code]
    end
    helper_method :invited_code

    def front_resource
      Masks::Client::Resource.new(issuer: Tenant.issuer_url(request), url: "#{request.base_url}/mcp", scopes: Grant::OFFERED,
                                  replay: ProofMark)
    end

    def presented?
      request.authorization.present?
    end

    def verified_request?
      presented? || super
    end

    def founder
      return front_resource.authenticate(request.authorization, **masks_proof).subject if presented?

      masked.subject if masks.authenticated?
    rescue Masks::Client::InvalidToken, Masks::Client::Forbidden
      nil
    end
end
