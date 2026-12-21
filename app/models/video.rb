class Video < ApplicationRecord
  include TenantScoped

  MOVIE = "movie".freeze
  EPISODE = "episode".freeze
  KINDS = [ MOVIE, EPISODE ].freeze
  FEATURE = 40.minutes
  CATCH_UP = 500
  SCANS = 10
  CAUGHT_UP = "videos:caught-up".freeze

  EPISODE_MARK = /(?:\A|[\s._\-\[(])(?:[Ss](?<season>\d{1,2})[\s._-]?[Ee](?<episode>\d{1,3})(?:[-Ee]+\d{1,3})*|(?<season>\d{1,2})[xX](?<episode>\d{2,3}))(?=[\s._\-\])\[]|\z)/
  YEAR = /(?:\A|[\s._\-\[(])(?<year>(?:19|20)\d\d)(?=[\s._\-\])\[]|\z)/
  COUNTRY = /\s*\(?\b(?<country>US|UK|GB|CA|AU|NZ|IE)\)?\z/
  SEASON_FOLDER = /\A(?:(?:season|series|staffel|saison|temporada|stagione)\s*\d{1,2}|S\d{1,2}|specials?|extras?)\z/i
  CAMERA = /\A(?:IMG|VID|MVI|MOV|DSC|DSCF|DJI|GOPR|GH\d|GX\d|PXL|RPReplay|Screen[\s_]?Recording|Screen[\s_]?Shot|Screenshot|Simulator|WhatsApp|Signal|Telegram|trim|FullSizeRender|Snapchat|video)[\s_\-.]/i
  DATED = /\A\d{4}[-._]?\d{2}[-._]?\d{2}(?:\D|\z)/
  JUNK = /\s(?:2160p|1080[pi]|720p|576p|480p|4k|uhd|hdr|hdr10|bluray|blu-ray|bdrip|brrip|web-?dl|webrip|hdtv|dvdrip|remux|x26[45]|h\.?26[45]|hevc|xvid|proper|repack|internal)\b.*\z/i

  belongs_to :feed
  belongs_to :detail, class_name: "VideoDetail", foreign_key: :detail_key, primary_key: :key, optional: true, inverse_of: false

  validates :kind, inclusion: { in: KINDS }
  validates :name, :detail_key, presence: true

  scope :seen_by, ->(grant) { joins(:feed).merge(Feed.readable_by(grant)) }
  scope :movies, -> { where(kind: MOVIE) }
  scope :episodes, -> { where(kind: EPISODE) }

  def self.file!(feed, analysis = feed.analysis)
    found = read(feed, analysis)
    return where(feed_id: feed.id).delete_all && nil if found.nil?

    tries = 0

    begin
      transaction(requires_new: true) do
        video = find_or_initialize_by(feed_id: feed.id)
        video.update!(found)
        video
      end
    rescue ActiveRecord::RecordNotUnique
      raise if (tries += 1) > 1

      retry
    end
  end

  def self.read(feed, analysis)
    probe = analysis&.step_result("probe")
    return nil unless probe.is_a?(Hash)
    return nil if analysis.step_result("memo").is_a?(Hash) || Episode.exists?(feed_id: feed.id)

    streams = Array(probe["streams"]).select { |stream| stream.is_a?(Hash) }
    return nil unless streams.any? { |stream| stream["type"] == "video" && !Analyzer::Media::STILLS.include?(stream["codec"].to_s) }

    path = Track.held(feed)&.locator_key.presence || feed.title.to_s
    return nil if Recording.memo_path?(path)

    named(path, seconds: probe["duration"].is_a?(Numeric) ? probe["duration"].to_f : nil)
  end

  def self.named(path, seconds: nil)
    folders = path.to_s.split("/").reject(&:blank?)
    file = File.basename(folders.pop.to_s, ".*")
    return nil if file.empty? || CAMERA.match?(file) || DATED.match?(file)

    episode_named(file, folders, seconds) || movie_named(file, folders, seconds)
  end

  def self.episode_named(file, folders, seconds)
    marked = EPISODE_MARK.match(file) or return nil
    shown = cleaned(marked.pre_match)
    shown = cleaned(folders.reverse.find { |folder| !SEASON_FOLDER.match?(folder.strip) }) if shown.nil?
    return nil if shown.nil?

    name, year, country = shown_as(shown)
    return nil if name.nil?

    {
      kind: EPISODE, name: name, year: year, country: country,
      season: marked[:season].to_i, episode: marked[:episode].to_i,
      episode_title: cleaned(" #{cleaned(marked.post_match)}".sub(JUNK, "")),
      detail_key: key(EPISODE, name, year, country), seconds: seconds
    }
  end

  def self.movie_named(file, folders, seconds)
    return nil unless seconds && seconds >= FEATURE

    found = dated_title(file) || dated_title(folders.last.to_s)
    return nil if found.nil?

    title, year = found
    { kind: MOVIE, name: title, year: year, country: nil, season: nil, episode: nil, episode_title: nil,
      detail_key: key(MOVIE, title, year, nil), seconds: seconds }
  end

  def self.dated_title(said)
    marks = said.to_enum(:scan, YEAR).map { Regexp.last_match }
    dotted = !said.include?(" ") && said.match?(/[._]/)
    marked = marks.reverse.find do |held|
      cleaned(held.pre_match) && held[:year].to_i <= Date.current.year + 1 && (dotted || "([".include?(said[held.begin(:year) - 1]))
    end
    return nil if marked.nil?

    [ cleaned(marked.pre_match), marked[:year].to_i ]
  end

  def self.shown_as(shown)
    country = shown[COUNTRY, :country]
    shown = shown.sub(COUNTRY, "") if country
    year = shown[/(?:\A|\s)\(?((?:19|20)\d\d)\)?\z/, 1]&.to_i
    shown = shown.sub(/\s*\(?(?:19|20)\d\d\)?\z/, "") if year
    [ cleaned(shown), year, country&.upcase ]
  end

  def self.cleaned(said)
    plain = said.to_s.gsub(/\[[^\]]*\]|\{[^}]*\}/, " ").tr("._", "  ").squish
    plain = plain.gsub(/\A[\s\-–:(]+|[\s\-–:(]+\z/, "").squish
    plain.truncate(Track::MOST).presence
  end

  def self.key(kind, name, year, country)
    Digest::SHA256.hexdigest([ kind, Track.plain(name), year, country ].join("\u0000"))[0, 24]
  end

  def self.catch_up!(scans: SCANS, tenant: Current.tenant)
    held = Rails.cache.read([ CAUGHT_UP, tenant&.id ]).to_i
    filed = 0

    scans.times do
      batch = Analysis.where(status: "done").where("analyses.id > ?", held).where("analyses.steps ? 'probe'")
                      .order(:id).limit(CATCH_UP).includes(feed: { references: :resource }).to_a
      break if batch.empty?

      filed += batch.count { |analysis| analysis.feed && file!(analysis.feed, analysis) }
      held = batch.last.id
    end

    Rails.cache.write([ CAUGHT_UP, tenant&.id ], held)
    filed
  end

  def title
    detail&.found? ? detail.title : name
  end

  def said
    held = detail if detail&.found?
    shown = [ held&.title || name, (held&.year || year)&.to_s ].compact.join(" ")
    lines = [ kind == EPISODE ? "TV episode of #{shown}, season #{season}, episode #{episode}" : "Movie: #{shown}" ]
    lines << "Episode: #{episode_named}" if kind == EPISODE && episode_named
    return lines.join("\n") if held.nil?

    lines << "Directed by #{held.directors.join(', ')}" if held.directors.any?
    lines << "Starring #{held.cast.filter_map { |person| person['name'] }.join(', ')}" if held.cast.any?
    lines << "Genres: #{held.genres.join(', ')}" if held.genres.any?
    lines << held.summary if held.summary.present?
    lines.join("\n")
  end

  def episode_named
    detail&.episode(season, episode)&.dig("title") || episode_title
  end
end
