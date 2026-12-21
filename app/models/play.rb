class Play < ApplicationRecord
  include TenantScoped

  ENOUGH = 4.minutes.to_i
  MOST_SECONDS = 12.hours.to_i
  KEY = /\A[\w-]{8,64}\z/

  belongs_to :feed, optional: true
  belongs_to :episode, optional: true

  validates :subject, :key, :started_at, presence: true

  scope :of, ->(subject) { where(subject: subject.to_s) }
  scope :since, ->(time) { where(started_at: time..) }

  def self.counts?(seconds:, length:)
    heard = seconds.to_f
    heard.positive? && heard >= [ length.to_f.positive? ? length.to_f / 2 : ENOUGH, ENOUGH ].min
  end

  def self.record!(subject:, key:, started_at:, seconds:, finished:, feed: nil, episode: nil)
    held = { tenant_id: (feed || episode).tenant_id, subject: subject, key: key, feed_id: feed&.id,
             episode_id: episode&.id, started_at: started_at, seconds: seconds.to_f.clamp(0, MOST_SECONDS),
             finished: finished }

    upsert(held, unique_by: %i[tenant_id subject key], update_only: %i[seconds finished])
    find_by!(tenant_id: held[:tenant_id], subject: subject, key: key)
  end
end
