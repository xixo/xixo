class CastController < ActionController::Base
  include Serving

  content_security_policy false

  def show
    link = CastLink.opened(params[:token]) or return head :not_found

    response.headers["Cache-Control"] = "private, no-store"
    response.headers["Referrer-Policy"] = "no-referrer"
    if link.reference then play(link)
    elsif link.episode then stream(link.episode)
    else draw(link.cover)
    end
  rescue Resource::Failed => e
    render plain: Redaction.scrub(e.message), status: :bad_gateway
  end

  private

    def play(link)
      held = link.reference.nearest(link.listener)

      serve(link.content_type, link.reference.filename, held.size) do |span|
        span ? held.content(offset: span.begin, length: span.size) : held.content
      end
    end

    def draw(cover)
      response.headers["X-Content-Type-Options"] = "nosniff"
      response.headers["Content-Security-Policy"] = Serving::SANDBOX
      send_data cover.body, type: cover.type, disposition: "inline"
    end
end
