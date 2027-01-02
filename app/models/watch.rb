class Watch < ApplicationRecord
  include TenantScoped

  MOST_SECONDS = 2.days.to_i
  MOST = 200
  ENDS_WITHIN = 0.97

  belongs_to :feed

  validates :subject, presence: true

  def self.keep!(feed, subject, seconds:, length: nil, finished: false)
    length = length.to_f.clamp(0, MOST_SECONDS) if length
    length = nil unless length&.positive?
    seconds = seconds.to_f.clamp(0, length || MOST_SECONDS)
    finished ||= length.present? && seconds >= length * ENDS_WITHIN
    held = { tenant_id: feed.tenant_id, feed_id: feed.id, subject: subject, seconds: finished ? 0 : seconds, length: length,
             finished_at: finished ? Time.current : nil }

    upsert(held, unique_by: %i[feed_id subject], update_only: %i[seconds length finished_at])
    find_by!(feed_id: feed.id, subject: subject)
  end

  def finished? = finished_at.present?
end
