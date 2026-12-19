class Listen < ApplicationRecord
  include TenantScoped

  MOST_SECONDS = 7.days.to_i

  belongs_to :episode

  validates :subject, presence: true

  def self.keep!(episode, subject, seconds:, finished:)
    held = { tenant_id: episode.tenant_id, episode_id: episode.id, subject: subject,
             seconds: finished ? 0 : seconds.to_f.clamp(0, MOST_SECONDS), finished_at: finished ? Time.current : nil }

    upsert(held, unique_by: %i[episode_id subject], update_only: %i[seconds finished_at])
    find_by!(episode_id: episode.id, subject: subject)
  end
end
