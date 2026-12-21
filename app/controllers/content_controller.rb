class ContentController < ApplicationController
  include Granted
  include Serving

  content_security_policy false

  CHUNK = 1.megabyte

  def show
    reference = find_reference or return head :not_found

    held = reference.nearest(grant)

    serve(reference.content_type, reference.filename, held.size) do |span|
      span ? held.content(offset: span.begin, length: span.size) : held.content
    end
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

    def chunks(blob, span)
      span ||= 0..(blob.byte_size - 1)

      Enumerator.new do |yielder|
        span.step(CHUNK) do |from|
          yielder << blob.download_chunk(from..[ from + CHUNK - 1, span.end ].min)
        end
      end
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
