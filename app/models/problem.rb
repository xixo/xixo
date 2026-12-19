class Problem < ApplicationRecord
  include TenantScoped

  KINDS = %w[error check].freeze
  QUIET_FOR = 1.day
  KEPT_FOR = 30.days
  MOST_TRIES = 3
  TRY_AGAIN = 10.minutes
  MOST_SHOWN = 200
  MOST_FROM_APPS = 50

  validates :signature, :kind, :first_at, :last_at, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :open, -> { where(closed_at: nil) }
  scope :closed, -> { where.not(closed_at: nil) }
  scope :errors_caught, -> { where(kind: "error") }
  scope :checks, -> { where(kind: "check") }
  scope :from_apps, -> { where.not(app: nil) }
  scope :newest_first, -> { order(last_at: :desc, id: :desc) }
  scope :unexplained, lambda {
    open.errors_caught.where(explained_at: nil, explain_tries: ...MOST_TRIES)
        .where("explain_tried_at IS NULL OR explain_tried_at < ?", TRY_AGAIN.ago)
  }

  class << self
    def caught!(held)
      transaction do
        problem = lock.find_or_initialize_by(signature: held.fetch("signature"))
        next if held["app"] && !problem.open_already? && open.from_apps.count >= MOST_FROM_APPS

        problem.caught(held)
        problem.save!
        problem
      end
    end

    def checked!(found)
      found.each do |signature, said|
        problem = find_or_initialize_by(signature: signature)
        problem.assign_attributes(kind: "check", last_at: Time.current, **said)
        problem.begin_again if problem.new_record? || problem.closed_at
        problem.save!
      end
      checks.open.where.not(signature: found.keys).update_all(closed_at: Time.current, updated_at: Time.current)
    end

    def tidy!
      errors_caught.open.where(last_at: ...QUIET_FOR.ago, updated_at: ...QUIET_FOR.ago).update_all(closed_at: Time.current, updated_at: Time.current)
      closed.where(closed_at: ...KEPT_FOR.ago).delete_all
    end
  end

  def caught(held)
    seen = moment(held["last_at"])
    self.kind = "error"
    self.error_class = held["error_class"]
    self.message = held["message"]
    self.place = held["place"]
    self.source = held["source"]
    self.version = held["version"]
    self.app = held["app"]
    self.screen = held["screen"]
    self.platform = held["platform"]
    self.stack = Array(held["stack"])
    self.ids = held["ids"].is_a?(Hash) ? held["ids"] : {}
    self.closed_at = nil if closed_at && seen > closed_at
    self.times += [ held["times"].to_i, 1 ].max
    self.first_at = [ first_at, moment(held["first_at"]) ].compact.min
    self.last_at = [ last_at, seen ].compact.max
  end

  def begin_again
    self.closed_at = nil
    self.first_at = Time.current
    self.times += 1
  end

  def headline
    title.presence || [ error_class, place.to_s[/'([^']+)'\z/, 1] ].compact.join(" in ")
  end

  def open_already? = persisted? && open?
  def open? = closed_at.nil?

  def explain!
    update!(explain_tries: explain_tries + 1, explain_tried_at: Time.current)
    told = Problem::Explanation.new(self).call
    update!(**told, explained_at: Time.current) if told
  end

  private

    def moment(value)
      [ Time.iso8601(value.to_s), Time.current ].min
    rescue ArgumentError
      Time.current
    end
end
