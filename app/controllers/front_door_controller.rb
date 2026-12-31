class FrontDoorController < ActionController::Base
  include Masks::Rails::Authentication

  allow_browser versions: :modern
  layout "front_door"

  def show
    return redirect_to(masks.handshake_path) unless masks.configured?
    return render(:welcome) unless masks.authenticated?

    @person = masked
    @listing = FrontDoor.new(masks)

    if @listing.tenants.one? && @listing.invitations.empty? && params[:all].blank?
      return redirect_to(@listing.tenants.first.url, allow_other_host: true)
    end

    render :show
  end

  def service
    expires_in 5.minutes, public: true
    render json: { issuer: Tenant.issuer_url(request), tenant_origin: ENV["XIXO_PUBLIC_ORIGIN"].sub("%{subdomain}", "{tenant}") }
  end
end
