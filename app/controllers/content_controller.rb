class ContentController < ApplicationController
  include Granted

  content_security_policy false

  CHUNK = 1.megabyte
  INLINE = %w[
    image/png image/jpeg image/gif image/webp image/avif image/bmp
    application/pdf application/json text/plain text/markdown text/csv
  ].freeze
  SANDBOX = "sandbox; default-src 'none'; img-src 'self' data:; media-src 'self'; style-src 'unsafe-inline'".freeze

  class Span
    PATTERN = /\Abytes=(\d*)-(\d*)\z/

    def self.asked(header, size)
      return nil if header.blank? || !size.is_a?(Integer) || size <= 0

      match = PATTERN.match(header.strip) or return nil
      first, last = match.captures
      if first.empty?
        return nil unless last.to_i.positive?

        return [ size - last.to_i, 0 ].max..(size - 1)
      end

      from = first.to_i
      return :unsatisfiable if from >= size

      to = last.empty? ? size - 1 : [ last.to_i, size - 1 ].min
      from..to if to >= from
    end
  end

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

    response.headers["Cache-Control"] = "private, max-age=86400"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Content-Security-Policy"] = SANDBOX
    send_data held.cover, type: held.cover_type, disposition: "inline"
  end

  private

    def serve(type, filename, size)
      kind = Rack::MediaType.type(type).to_s

      response.headers["Content-Type"] = type
      response.headers["X-Content-Type-Options"] = "nosniff"
      response.headers["Accept-Ranges"] = "bytes"
      response.headers["Content-Security-Policy"] = SANDBOX unless kind == "application/pdf"
      response.headers["Content-Disposition"] =
        ActionDispatch::Http::ContentDisposition.format(
          disposition: inline?(kind) ? "inline" : "attachment",
          filename: filename
        )

      span = Span.asked(request.headers["Range"], size)

      if span == :unsatisfiable
        response.headers["Content-Range"] = "bytes */#{size}"
        return head :range_not_satisfiable
      end

      if span
        response.status = :partial_content
        response.headers["Content-Range"] = "bytes #{span.begin}-#{span.end}/#{size}"
        response.headers["Content-Length"] = span.size.to_s
      elsif size.is_a?(Integer) && size.positive?
        response.headers["Content-Length"] = size.to_s
      end

      self.response_body = yield(span)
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

    def inline?(kind)
      return false if params[:download]

      INLINE.include?(kind) || MimeType.video?(kind) || MimeType.audio?(kind)
    end

    def find_reference
      Reference.reachable_by(grant).where(feed: Feed.readable_by(grant)).find_by(id: params[:id])
    end

    def find_feed
      Feed.readable_by(grant).find_by(id: params[:id])
    end
end
