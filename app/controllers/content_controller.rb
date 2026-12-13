class ContentController < ApplicationController
  include Granted

  content_security_policy false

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
    type = reference.content_type
    kind = Rack::MediaType.type(type).to_s

    response.headers["Content-Type"] = type
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Accept-Ranges"] = "bytes"
    response.headers["Content-Security-Policy"] = SANDBOX unless kind == "application/pdf"
    response.headers["Content-Disposition"] =
      ActionDispatch::Http::ContentDisposition.format(
        disposition: inline?(kind) ? "inline" : "attachment",
        filename: reference.filename
      )

    span = Span.asked(request.headers["Range"], reference.size)

    if span == :unsatisfiable
      response.headers["Content-Range"] = "bytes */#{reference.size}"
      return head :range_not_satisfiable
    end

    if span
      response.status = :partial_content
      response.headers["Content-Range"] = "bytes #{span.begin}-#{span.end}/#{reference.size}"
      response.headers["Content-Length"] = span.size.to_s
      self.response_body = reference.content(offset: span.begin, length: span.size)
    else
      self.response_body = reference.content
    end
  rescue Resource::Failed => e
    render plain: Redaction.scrub(e.message), status: :bad_gateway
  end

  private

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
end
