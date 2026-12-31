class AlbumDetail < ApplicationRecord
  include TenantScoped

  RETRY_AFTER = 30.days
  RETRY_FAILED_AFTER = 1.day
  BATCH = 40
  GIVE_UP_AFTER = 3

  scope :found, -> { where.not(source_id: nil) }

  def self.wanted(limit = BATCH, tracks: Track.all)
    tracks.where.not(album_key: nil)
         .where("coalesce(tracks.album_artist, tracks.artist) IS NOT NULL")
         .where.not(tracks: { album_key: where("source_id IS NOT NULL OR looked_at >= ?", RETRY_AFTER.ago).select(:album_key) })
         .group("tracks.album_key").order(Arel.sql("min(tracks.id)")).limit(limit)
         .pluck(Arel.sql("tracks.album_key"), Arel.sql("min(tracks.album)"), Arel.sql(Album::BY), Arel.sql("count(*)"))
  end

  def self.look_up!(music, limit: BATCH)
    failed = 0
    matched = 0

    heard = music.owner_subject ? Track.joins(:feed).merge(Feed.readable_to(music.owner_subject)) : Track.all

    wanted(limit, tracks: heard).each do |key, title, artist, count|
      break if failed >= GIVE_UP_AFTER

      found = music.release(album: title, artist: artist, tracks: count)
      keep!(key, music, found)
      matched += 1 if found
    rescue Resource::Failed
      failed += 1
      put_off!(key, music)
    end

    matched
  end

  def self.uncovered
    found.where(cover: nil).where("cover_looked_at IS NULL OR cover_looked_at < ?", RETRY_AFTER.ago)
  end

  def self.cover_up!(music, limit: BATCH)
    return 0 unless music.fetches_covers?

    failed = 0

    uncovered.where(source: music.provider).order(Arel.sql("cover_looked_at NULLS FIRST, id")).limit(limit).to_a.count do |detail|
      next false if failed >= GIVE_UP_AFTER

      found = music.cover_of(detail.source_id)
      detail.update!(cover: found&.fetch(:body), cover_type: found&.fetch(:type), cover_looked_at: Time.current)
      found.present?
    rescue Resource::Failed => e
      failed += 1
      detail.update!(cover_looked_at: (RETRY_AFTER - RETRY_FAILED_AFTER).ago) if e.message.match?(PoliteLookup::MISSING)
      false
    end
  end

  def self.put_off!(key, music)
    find_or_initialize_by(album_key: key).update!(source: music.provider, looked_at: (RETRY_AFTER - RETRY_FAILED_AFTER).ago)
  end

  def self.fill_in!(track)
    found.select(:id, :album_key, :year, :tracks).find_by(album_key: track.album_key)&.fill!
    track.reload
  end

  def self.keep!(key, music, found)
    detail = find_or_initialize_by(album_key: key)
    detail.assign_attributes(source: music.provider, looked_at: Time.current)
    if found
      detail.assign_attributes(source_id: found[:id], title: found[:title], artist: found[:artist], year: found[:year],
                               tracks: found[:tracks], cover: found[:cover]&.fetch(:body), cover_type: found[:cover]&.fetch(:type),
                               cover_looked_at: found[:cover_asked] == false ? nil : Time.current)
    end
    detail.save!
    detail.fill! if found
    detail
  end

  def cover? = cover.present?

  def fill!
    Track.where(album_key: album_key, year: nil).update_all(year: year) if year

    listed = tracks.group_by { |track| Track.plain(track["title"]) }.select { |_, same| same.one? }.transform_values(&:first)
    Track.where(album_key: album_key, number: nil).find_each do |track|
      held = listed[Track.plain(track.title)] or next
      track.update_columns(number: held["number"], disc: track.disc || held["disc"])
    end
  end
end
