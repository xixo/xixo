class EmailReading
  MOST_BYTES = 25.megabytes
  MOST_INLINE = 2.megabytes
  MOST_KEPT = 4.megabytes
  KEPT_FOR = 7.days
  REMOTE = %r{\A\s*(?:https?:)?//}i
  CSS_URL = /url\(\s*(['"]?)(.*?)\1\s*\)/i
  DROPPED = %w[link meta base style title head form input button select textarea option].freeze
  LAYOUT = 'table[role="presentation"], table[cellpadding], table[width]'.freeze

  class Unreadable < StandardError; end

  Result = Data.define(:html, :remote_images)

  def self.of(feed, grant, remote: false)
    raise Unreadable, "This item is not an email." unless feed.mime == EmailPreview::MIME

    new(source(feed, grant)).read(remote: remote)
  end

  def self.source(feed, grant)
    reference = MailCopy.of(feed) || feed.reference&.nearest(grant) || raise(Unreadable, "This email has no file to read.")

    kept(reference) || fetched(reference).tap { |bytes| keep(reference, bytes) }
  end

  def self.fetched(reference)
    io = reference.download
    bytes = io.read(MOST_BYTES + 1).to_s
    raise Unreadable, "This email is too large to show here." if bytes.bytesize > MOST_BYTES

    bytes
  rescue Resource::Failed, Download::Failed, IOError, SystemCallError, Net::IMAP::Error
    raise Unreadable, "This email cannot be read right now. Its mailbox did not answer."
  ensure
    io.close if io.respond_to?(:close)
  end

  def self.kept(reference)
    sealed = Rails.cache.read(kept_at(reference))
    sealed && Base64.strict_decode64(sealer.decrypt(sealed))
  rescue ActiveRecord::Encryption::Errors::Base, ArgumentError
    nil
  end

  def self.keep(reference, bytes)
    return if bytes.bytesize > MOST_KEPT

    Rails.cache.write(kept_at(reference), sealer.encrypt(Base64.strict_encode64(bytes)), expires_in: KEPT_FOR)
  end

  def self.kept_at(reference)
    [ "email_reading", reference.tenant_id, reference.id, Digest::SHA256.hexdigest(reference.locator_key.to_s) ]
  end

  def self.sealer = ActiveRecord::Encryption.encryptor

  def initialize(bytes)
    @mail = Mail.new(bytes)
  end

  def read(remote: false)
    doc = Loofah.html5_fragment(body)
    designed = doc.at_css(LAYOUT).present?
    counted = guard(doc, remote)
    doc.scrub!(:prune)
    doc.css(DROPPED.join(",")).each(&:remove)
    doc.css("a[href]").each do |link|
      link["target"] = "_blank"
      link["rel"] = "noopener noreferrer"
    end
    Result.new(html: page(doc.to_html, remote, designed), remote_images: counted)
  end

  private

    def body
      html = part("text/html")
      return utf8(html.decoded) if html

      text = part("text/plain")
      %(<pre class="plain">#{ERB::Util.html_escape(text ? utf8(text.decoded) : '')}</pre>)
    end

    def part(type)
      return @mail if !@mail.multipart? && @mail.mime_type.to_s.downcase == type

      @mail.all_parts.find { |piece| piece.mime_type.to_s.downcase == type && !piece.attachment? }
    end

    def utf8(text)
      text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
    end

    def guard(doc, remote)
      counted = 0

      doc.css("img[src]").each do |image|
        source = image["src"].to_s
        if source.start_with?("cid:")
          inlined = inline(source.delete_prefix("cid:"))
          inlined ? image["src"] = inlined : image.remove_attribute("src")
        elsif source.match?(REMOTE)
          counted += 1
          image.remove_attribute("src") unless remote
        end
      end

      doc.css("[srcset]").each { |node| node.remove_attribute("srcset") unless remote }
      doc.css("[background]").each do |node|
        next unless node["background"].to_s.match?(REMOTE)

        counted += 1
        node.remove_attribute("background") unless remote
      end
      doc.css("[style]").each do |node|
        style = node["style"].to_s
        next unless style.match?(CSS_URL)

        counted += style.scan(CSS_URL).count { |(_, found)| found.match?(REMOTE) }
        node["style"] = style.gsub(CSS_URL) { |found| remote && $2.match?(REMOTE) ? found : "none" }
      end
      counted
    end

    def inline(id)
      piece = @mail.all_parts.find { |held| held.content_id.to_s.delete("<>") == id }
      return unless piece&.mime_type.to_s.start_with?("image/")

      data = piece.decoded
      "data:#{piece.mime_type};base64,#{Base64.strict_encode64(data)}" if data.bytesize <= MOST_INLINE
    end

    def page(inner, remote, designed)
      images = remote ? "data: https: http:" : "data:"

      <<~HTML
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src #{images}; style-src 'unsafe-inline'; font-src data:">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="no-referrer">
        <style>
          :root { color-scheme: light; }
          body { margin: 0; padding: 16px; background: #fff; color: #1d1d1f; font: 15px/1.5 -apple-system, BlinkMacSystemFont, system-ui, sans-serif; overflow-wrap: anywhere; }
          body.designed { padding: 0; }
          img { max-width: 100%; height: auto; }
          [style*="max-width:100%"], [style*="max-width: 100%"] { box-sizing: border-box; }
          table { max-width: 100%; }
          pre.plain { white-space: pre-wrap; font: inherit; margin: 0; }
        </style>
        </head><body#{' class="designed"' if designed}>#{inner}</body></html>
      HTML
    end
end
