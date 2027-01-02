class ContentController < ApplicationController
  include Granted
  include Serving

  content_security_policy false

  CHUNK = 1.megabyte

  def show
    reference = find_reference or return head :not_found

    held = reference.nearest(grant)

    if request.authorization.blank? && (found = address_of(reference, held))
      response.headers["Cache-Control"] = "private, no-store"
      return redirect_to(found, allow_other_host: true)
    end

    serve(reference.content_type, reference.filename, held.size) do |span|
      span ? held.content(offset: span.begin, length: span.size) : held.content
    end
  rescue Resource::Failed => e
    render plain: Redaction.scrub(e.message), status: :bad_gateway
  end

  def address
    reference = find_reference or return head :not_found
    found = address_of(reference, reference.nearest(grant))

    response.headers["Cache-Control"] = "private, no-store"
    render json: { url: found, expires_at: (Resource::S3::READABLE_FOR.from_now.iso8601 if found) }
  end

  def segments
    reference = find_reference or return head :not_found
    return head :not_found unless Segments.cuts?(reference)

    held = Segments.new(reference, plain: params[:plain].present?, size: Segments.size(params[:size]))
    return head :not_found if held.direct?

    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"

    if params[:part].nil?
      render plain: held.choices? ? held.master : held.playlist, content_type: Segments::TYPE
    elsif params[:part].to_s.match?(/\A\d{1,6}\z/)
      send_part held.segment(params[:part].to_i)
    else
      head :not_found
    end
  rescue Segments::Direct
    head :not_found
  rescue Segments::Unplayable => e
    render plain: e.message, status: :unprocessable_entity
  rescue Resource::Failed => e
    render plain: Redaction.scrub(e.message), status: :bad_gateway
  end

  def staged
    staged = find_feed&.staged or return head :not_found

    serve(staged.content_type, staged.filename, staged.size) do |span|
      chunks(staged.blob, span)
    end
  end

  def cover
    held = Album.cover(params[:key].to_s, grant) or return head :not_found

    draw held.cover, held.cover_type
  end

  def poster
    held = Shown.poster(params[:key].to_s, grant) or return head :not_found

    draw held.poster, held.poster_type
  end

  def episode_audio
    episode = Episode.find_by(id: params[:id]) or return head :not_found

    response.headers["Cache-Control"] = "private, no-store"
    stream episode
  end

  def podcast_cover
    held = Podcast.cover(params[:id]) or return head :not_found

    draw held.body, held.type
  end

  def found_podcast_cover
    held = Podcast::Directory.cover(params[:token]) or return head :not_found

    draw held.body, held.type
  end

  private

    def draw(body, type)
      response.headers["Cache-Control"] = "private, max-age=86400"
      response.headers["X-Content-Type-Options"] = "nosniff"
      response.headers["Content-Security-Policy"] = SANDBOX
      send_data body, type: type, disposition: "inline"
    end

    def send_part(part)
      response.headers["Content-Type"] = Segments::SEGMENT
      response.headers["Content-Disposition"] = "inline"

      self.response_body = part
    end

    def chunks(blob, span)
      span ||= 0..(blob.byte_size - 1)

      Enumerator.new do |yielder|
        span.step(CHUNK) do |from|
          yielder << blob.download_chunk(from..[ from + CHUNK - 1, span.end ].min)
        end
      end
    end

    def address_of(reference, held)
      held.resource.address(held.locator, type: reference.content_type,
                                          disposition: disposition(Rack::MediaType.type(reference.content_type).to_s, reference.filename))
    end

    def authorize
      super && grant.permit!("xixo:catalog:read")
    rescue Grant::Denied => e
      refuse(Masks::Client::InvalidToken.new(e.message))
    end

    def find_reference
      Reference.reachable_by(grant).where(feed: Feed.readable_by(grant)).find_by(id: params[:id])
    end

    def find_feed
      Feed.readable_by(grant).find_by(id: params[:id])
    end
end
