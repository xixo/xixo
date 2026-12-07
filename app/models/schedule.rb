class Schedule < ApplicationRecord
  TURNS = 6
  MINIMUM_INTERVAL = 1.minute
  MOVES_PER_RUN = 20
  BYTES_PER_RUN = 2.gigabytes
  SOURCES_KEPT = 20
  ARRIVALS_KEPT = 200
  ARRIVALS_SHOWN = 40
  ARRIVAL_WAIT = 2.minutes
  ARRIVED = "arrived".freeze
  LAYOUTS = { "" => nil, "year" => "%Y", "month" => "%Y/%m", "day" => "%Y/%m/%d" }.freeze
  LAYOUT_SAID = { "year" => "by year", "month" => "by year and month", "day" => "by year, month, and day" }.freeze

  include TenantScoped

  belongs_to :feed
  belongs_to :runs_on, class_name: "Resource", optional: true

  validates :prompt, presence: true
  validates :feed_id, uniqueness: { scope: :tenant_id }
  validates :interval, numericality: { greater_than_or_equal_to: MINIMUM_INTERVAL.to_i },
                       allow_nil: true
  validates :moves_per_run, :bytes_per_run, numericality: { greater_than: 0, only_integer: true }, allow_nil: true
  validates :layout, inclusion: { in: LAYOUTS.keys }
  validate :only_an_address_runs_itself
  validate :runs_on_a_model_server

  before_save :keep_next_run

  scope :running, -> { where.not(interval: nil).where(paused_at: nil) }
  scope :due, -> { running.where(next_run_at: ..Time.current) }

  def turns_allowed = turns.presence || TURNS

  def moves_allowed = moves_per_run.presence || MOVES_PER_RUN

  def bytes_allowed = bytes_per_run.presence || BYTES_PER_RUN

  def scheduled? = interval.present? && paused_at.nil?

  def laid_out? = LAYOUTS[layout.to_s].present?

  def layout_said = LAYOUT_SAID[layout.to_s]

  def placed(into, feed)
    pattern = LAYOUTS[layout.to_s]
    at = feed&.own_time if pattern
    return into.to_s if at.nil?

    [ into.to_s.presence, at.strftime(pattern) ].compact.join("/")
  end

  def paused? = paused_at.present?

  def pause! = update!(paused_at: Time.current)

  def resume! = update!(paused_at: nil)

  def run!
    update_columns(ran_at: Time.current)
    feed.analyze!(cause: "schedule").tap do |held|
      held.update_columns(requested_by: speaks_for) if speaks_for.present?
      schedule_next!
    end
  end

  def schedule_next!
    return unless scheduled?

    update_columns(next_run_at: Time.current + interval.seconds)
  end

  def self.drawing_from(resource_id)
    where("schedules.sources @> ?", [ resource_id.to_s ].to_json)
  end

  def source_ids
    Array(sources).map(&:to_s)
  end

  def learned!(resource_id)
    held = (source_ids - [ resource_id.to_s ] + [ resource_id.to_s ]).last(SOURCES_KEPT)
    update_columns(sources: held) unless held == source_ids
  end

  def arrived!(feed_id)
    notice = false

    with_lock do
      notice = arrivals_noticed_at.nil? || arrivals_noticed_at < (ARRIVAL_WAIT * 2).ago
      update_columns(arrived: (Array(arrived).map(&:to_s) | [ feed_id.to_s ]).last(ARRIVALS_KEPT),
                     arrivals_noticed_at: notice ? Time.current : arrivals_noticed_at)
    end

    OrganizeArrivalsJob.set(wait: ARRIVAL_WAIT).perform_later(id) if notice
  end

  def take_arrivals!(most = ARRIVALS_SHOWN)
    held = []

    with_lock do
      pending = Array(arrived).map(&:to_s)
      held = pending.first(most)
      update_columns(arrived: pending.drop(most), arrivals_noticed_at: nil)
    end

    held
  end

  def arrivals_pending? = Array(arrived).any?

  def run_for_arrivals!(feed_ids)
    update_columns(ran_at: Time.current)
    now = Time.current.iso8601(3)

    Analysis.open!(feed: feed, cause: "arrival").tap do |held|
      held.update_columns(requested_by: speaks_for) if speaks_for.present?
      held.write_step!(ARRIVED, { "started_at" => now, "finished_at" => now, "result" => feed_ids.first(ARRIVALS_SHOWN) })
      AnalyzeFeedJob.enqueue(feed, held)
    end
  end

  private

    def keep_next_run
      if !scheduled?
        self.next_run_at = nil
      elsif !next_run_at_changed? && (next_run_at.nil? || interval_changed?)
        self.next_run_at = Time.current + interval.seconds
      end
    end

    def runs_on_a_model_server
      return if runs_on_id.nil?
      return if runs_on&.capabilities&.include?(:inference)

      errors.add(:runs_on, "is not a model server")
    end

    def only_an_address_runs_itself
      return if feed.nil? || feed.address?

      errors.add(:feed, "is not an address, so it has nothing to run")
    end
end
