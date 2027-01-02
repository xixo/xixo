class CastLink
  LASTS = 6.hours
  MOST = 200
  REFERENCE = %r{\A/references/(\d{1,18})/content\z}
  COVER = %r{\A/albums/([A-Za-z0-9_-]{1,128})/cover(?:\?v=\d+)?\z}

  SHOW = %r{\A/podcasts/(\d{1,18})/cover(?:\?v=\d+)?\z}

  EPISODE = %r{\A/episodes/(\d{1,18})/audio\z}

  ENDING = /\A\.[a-z0-9]{1,5}\z/
  SPOKEN = {
    "audio/mp3" => "audio/mpeg", "audio/x-mp3" => "audio/mpeg", "audio/x-mpeg" => "audio/mpeg",
    "audio/x-flac" => "audio/flac", "audio/x-m4a" => "audio/mp4", "audio/m4a" => "audio/mp4",
    "audio/x-wav" => "audio/wav", "audio/vnd.wave" => "audio/wav", "audio/wave" => "audio/wav", "audio/x-aac" => "audio/aac"
  }.freeze

  Cover = Data.define(:body, :type)
  Listener = Data.define(:speaks_for)

  attr_reader :path, :listener

  def self.for(paths, grant)
    paths.uniq.filter_map do |path|
      link = new(path, Listener.new(speaks_for: grant.speaks_for))
      link if link.opens?
    end
  end

  def self.opened(token)
    tenant, subject, path = verifier.verified(token.to_s)
    return nil unless path && tenant == Current.tenant&.id

    link = new(path, Listener.new(speaks_for: subject))
    link if link.opens?
  end

  def self.verifier
    Rails.application.message_verifier("cast")
  end

  def initialize(path, listener)
    @path = path.to_s
    @listener = listener
  end

  def opens?
    reference.present? || episode.present? || cover.present?
  end

  def url
    "/cast/#{name}?token=#{CGI.escape(self.class.verifier.generate([ Current.tenant.id, listener.speaks_for, path ], expires_in: LASTS))}"
  end

  def content_type
    return episode.sound(nil) if episode
    return Segments::TYPE if parts?

    said = (reference ? reference.content_type : cover.type).to_s

    SPOKEN.fetch(Rack::MediaType.type(said), said)
  end

  def video?
    reference.present? && reference.role == Reference::ORIGINAL && MimeType.video?(reference.content_type)
  end

  def parts?
    return @parts if defined?(@parts)

    @parts = video? && Segments.cuts?(reference) && !Segments.new(reference, plain: true).direct?
  end

  def name
    return "episode.mp3" if episode
    return "video.m3u8" if parts?

    ending = reference && File.extname(reference.filename.to_s).downcase[ENDING]

    return "video#{ending}" if video?

    reference && song?(reference) ? "song#{ending}" : "cover.#{content_type.end_with?('png') ? 'png' : 'jpg'}"
  end

  def reference
    return @reference if defined?(@reference)

    id = path[REFERENCE, 1]
    held = Reference.reachable_by(listener).where(feed: Feed.readable_by(listener)).find_by(id: id) if id
    @reference = held if held && (played?(held) || held.role == Reference::THUMBNAIL)
  end

  def episode
    return @episode if defined?(@episode)

    id = path[EPISODE, 1]
    @episode = id && Episode.find_by(id: id)
  end

  def cover
    return @cover if defined?(@cover)

    key = path[COVER, 1]
    show = path[SHOW, 1]
    @cover = key ? drawn(Album.cover(key, listener)) : show && Podcast.cover(show)
  end

  private

    def drawn(detail)
      Cover.new(body: detail.cover, type: detail.cover_type) if detail
    end

    def played?(held)
      held.role == Reference::ORIGINAL && (MimeType.audio?(held.content_type) || MimeType.video?(held.content_type))
    end

    def song?(held)
      held.role == Reference::ORIGINAL && MimeType.audio?(held.content_type)
    end
end
