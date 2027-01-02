class CastController < ActionController::Base
  include Serving

  content_security_policy false

  def show
    link = CastLink.opened(params[:token]) or return head :not_found

    response.headers["Cache-Control"] = "private, no-store"
    response.headers["Referrer-Policy"] = "no-referrer"
    if link.parts? then cut(link)
    elsif link.reference then play(link)
    elsif link.episode then stream(link.episode)
    else draw(link.cover)
    end
  rescue Segments::Direct
    head :not_found
  rescue Segments::Unplayable => e
    render plain: e.message, status: :unprocessable_entity
  rescue Resource::Failed => e
    render plain: Redaction.scrub(e.message), status: :bad_gateway
  end

  private

    def cut(link)
      size = Segments.size(params[:size])
      held = Segments.new(link.reference, plain: true, size: size)
      token = CGI.escape(params[:token].to_s)
      response.headers["Access-Control-Allow-Origin"] = "*"
      response.headers["X-Content-Type-Options"] = "nosniff"

      if params[:part].nil? && held.choices?
        render plain: held.master { |offered| "video.m3u8?token=#{token}&size=#{offered}" }, content_type: Segments::TYPE
      elsif params[:part].nil?
        render plain: held.playlist { |index| "video.ts?token=#{token}&part=#{index}#{"&size=#{size}" if size}" }, content_type: Segments::TYPE
      elsif params[:part].to_s.match?(/\A\d{1,6}\z/)
        response.headers["Content-Type"] = Segments::SEGMENT
        self.response_body = held.segment(params[:part].to_i)
      else
        head :not_found
      end
    end

    def play(link)
      held = link.reference.nearest(link.listener)
      response.headers["Access-Control-Allow-Origin"] = "*" if link.video?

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
