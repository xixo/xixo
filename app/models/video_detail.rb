class VideoDetail < ApplicationRecord
  include TenantScoped

  RETRY_AFTER = 30.days
  RETRY_FAILED_AFTER = 1.day
  BATCH = 20
  GIVE_UP_AFTER = 3

  scope :found, -> { where.not(source_id: nil) }

  def self.wanted(limit = BATCH, videos: Video.all)
    videos.where.not(detail_key: where("source_id IS NOT NULL OR looked_at >= ?", RETRY_AFTER.ago).select(:key))
          .group(:detail_key).order(Arel.sql("min(videos.id)")).limit(limit)
          .pluck(:detail_key, Arel.sql("min(videos.kind)"), Arel.sql("min(videos.name)"), Arel.sql("min(videos.year)"),
                 Arel.sql("min(videos.country)"))
  end

  def self.look_up!(lookup, limit: BATCH)
    failed = 0
    matched = 0
    seen = lookup.owner_subject ? Video.joins(:feed).merge(Feed.readable_to(lookup.owner_subject)) : Video.all

    wanted(limit, videos: seen).each do |key, kind, name, year, country|
      break if failed >= GIVE_UP_AFTER

      found = kind == Video::EPISODE ? lookup.show(name: name, year: year, country: country) : lookup.movie(title: name, year: year)
      keep!(key, kind, lookup, found)
      matched += 1 if found
    rescue Resource::Failed
      failed += 1
      put_off!(key, kind, lookup)
    end

    matched
  end

  def self.put_off!(key, kind, lookup)
    find_or_initialize_by(key: key).update!(kind: kind, source: lookup.provider, looked_at: (RETRY_AFTER - RETRY_FAILED_AFTER).ago)
  end

  def self.keep!(key, kind, lookup, found)
    detail = find_or_initialize_by(key: key)
    detail.assign_attributes(kind: kind, source: lookup.provider, looked_at: Time.current)
    if found
      detail.assign_attributes(source_id: found[:id], title: found[:title], year: found[:year], summary: found[:summary],
                               genres: found[:genres], cast: found[:cast], directors: found[:directors], runtime: found[:runtime],
                               episodes: found[:episodes], poster: found[:poster]&.fetch(:body), poster_type: found[:poster]&.fetch(:type))
    end
    detail.save!
    Video.where(detail_key: key).includes(:feed).find_each { |video| SearchIndex.index(video.feed) } if found
    detail
  end

  def found? = source_id.present?

  def poster? = poster.present?

  def episode(season, number)
    episodes.find { |held| held["season"] == season && held["number"] == number }
  end
end
