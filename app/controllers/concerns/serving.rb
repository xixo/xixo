module Serving
  extend ActiveSupport::Concern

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

  private

    def serve(type, filename, size, most: nil)
      kind = Rack::MediaType.type(type).to_s

      response.headers["Content-Type"] = type
      response.headers["X-Content-Type-Options"] = "nosniff"
      response.headers["Accept-Ranges"] = "bytes"
      response.headers["Content-Security-Policy"] = SANDBOX unless kind == "application/pdf"
      response.headers["Content-Disposition"] = disposition(kind, filename)

      span = Span.asked(request.headers["Range"], size)

      if span == :unsatisfiable
        response.headers["Content-Range"] = "bytes */#{size}"
        return head :range_not_satisfiable
      end

      if span
        span = span.begin..[ span.end, span.begin + most - 1 ].min if most
        response.status = :partial_content
        response.headers["Content-Range"] = "bytes #{span.begin}-#{span.end}/#{size}"
        response.headers["Content-Length"] = span.size.to_s
      elsif size.is_a?(Integer) && size.positive?
        response.headers["Content-Length"] = size.to_s
      end

      self.response_body = yield(span)
    end

    def stream(episode)
      held = episode.stream

      open_ended = request.headers["Range"].to_s.strip.end_with?("-")

      serve(held.content_type, held.filename, held.size, most: (Episode::Stream::WINDOW if open_ended)) do |span|
        held.windows(span || (0..(held.size - 1)))
      end
    rescue Download::Failed, Podcast::Source::Unreadable => e
      %w[Content-Length Content-Range Content-Disposition].each { |name| response.headers.delete(name) }
      render plain: Podcast.told(e), status: :bad_gateway
    end

    def disposition(kind, filename)
      ActionDispatch::Http::ContentDisposition.format(disposition: inline?(kind) ? "inline" : "attachment", filename: filename)
    end

    def inline?(kind)
      return false if params[:download]

      INLINE.include?(kind) || MimeType.video?(kind) || MimeType.audio?(kind)
    end
end
