class FrontDoorController < ActionController::Base
  include Masks::Rails::Authentication

  allow_browser versions: :modern
  layout "front_door"

  def show
    return redirect_to(masks.handshake_path) unless masks.configured?
    return render(:welcome) unless masks.authenticated?

    @person = masked
    @listing = FrontDoor.new(masks)

    only, another = @listing.tenants

    if only && another.nil? && @listing.invitations.empty? && params[:all].blank?
      return redirect_to(only.url, allow_other_host: true)
    end

    render :show
  rescue Masks::Client::Unavailable
    head :service_unavailable
  rescue Masks::Client::Error
    masks.forget
    render :welcome
  end

  def resource
    expires_in 5.minutes, public: true
    render json: { resource: "#{request.base_url}/mcp", authorization_servers: [ Tenant.issuer_url(request) ],
                   scopes_supported: Grant::SCOPES, scope_descriptions: Grant::OFFERED }
  end

  def service
    expires_in 5.minutes, public: true
    render json: { issuer: Tenant.issuer_url(request), tenant_origin: ENV["XIXO_PUBLIC_ORIGIN"].sub("%{subdomain}", "{tenant}"),
                   resource: "#{request.base_url}/mcp", scopes_supported: Grant::SCOPES }
  end
end
