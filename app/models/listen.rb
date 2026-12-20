class Listen < ApplicationRecord
  include TenantScoped

  MOST_SECONDS = 7.days.to_i

  belongs_to :episode

  validates :subject, presence: true

  def self.keep!(episode, subject, seconds:, finished:)
    held = { tenant_id: episode.tenant_id, episode_id: episode.id, subject: subject,
             seconds: finished ? 0 : seconds.to_f.clamp(0, MOST_SECONDS), finished_at: finished ? Time.current : nil }
    held[:added_at] = nil if finished

    upsert(held, unique_by: %i[episode_id subject], update_only: held.keys & %i[seconds finished_at added_at])
    find_by!(episode_id: episode.id, subject: subject)
  end

  def self.next!(episode, subject)
    held = { tenant_id: episode.tenant_id, episode_id: episode.id, subject: subject, added_at: Time.current, finished_at: nil }

    upsert(held, unique_by: %i[episode_id subject], update_only: %i[added_at finished_at])
  end
end
