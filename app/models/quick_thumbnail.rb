class QuickThumbnail
  MIMES = %w[image/jpeg image/png image/webp image/gif image/heic image/heif image/avif].freeze
  MOST_BYTES = 100.megabytes
  MOST_PIXELS = 200_000_000
  QUALITY = 82

  def self.wanted?(mime, size)
    MIMES.include?(mime.to_s) && size.to_i.between?(1, MOST_BYTES)
  end

  def self.render!(feed)
    held = feed.staged || feed.reference
    return nil if held.nil? || !wanted?(held.mime, held.size) || rendered?(feed)

    image = render(held)
    return nil if image.nil? || rendered?(feed)

    store = Resource.internal!(:derived)
    key = "#{feed.id}/#{Reference::THUMBNAIL}.jpg"
    locator = store.upload(key, image)

    Reference.record!(feed: feed, resource: store, locator: locator, locator_key: key,
                      role: Reference::THUMBNAIL, mime: Reference::RENDERED_AS)
  end

  def self.rendered?(feed)
    feed.references.in_role(Reference::THUMBNAIL).exists?
  end

  def self.render(held)
    require "vips"
    Vips.block_untrusted(true)

    edge = Setting.read("thumbnail_size", subject: nil).to_i
    io = held.download
    bytes = io.read(MOST_BYTES + 1)
    return nil if bytes.nil? || bytes.bytesize > MOST_BYTES

    header = Vips::Image.new_from_buffer(bytes, "")
    return nil if header.width * header.height > MOST_PIXELS

    image = Vips::Image.thumbnail_buffer(bytes, edge, size: :down, export_profile: "srgb")
    image = image.flatten(background: Sight::WHITE) if image.has_alpha?
    image.jpegsave_buffer(Q: QUALITY, **Sight.stripped)
  rescue Vips::Error => e
    Rails.logger.warn "a quick thumbnail could not be rendered: #{e.message.squish.truncate(200)}"
    nil
  ensure
    io&.close
  end
end
