class Usage
  DAYS = [ 7, 30 ].freeze
  ANSWERED = "answered".freeze
  ELSEWHERE = "world".freeze
  MEDIAN = "percentile_cont(0.5) WITHIN GROUP (ORDER BY %s)".freeze
  ANSWER_SECONDS = "EXTRACT(EPOCH FROM analyses.finished_at - analyses.created_at)".freeze

  attr_reader :days, :since

  def self.searched(page)
    Tally.add("searches")
    Tally.add("searches_empty") if page.total.to_i.zero?
  end

  def initialize(days: 7)
    @days = DAYS.include?(days.to_i) ? days.to_i : DAYS.first
    @since = @days.days.ago
  end

  def asks = asked.count
  def asks_from_catalog = asked.where(reason_is(ANSWERED)).count
  def asks_elsewhere = asked.where(reason_is(ELSEWHERE)).count
  def asks_failed = asked.where(status: "failed").count

  def answer_seconds_median
    answered.pick(Arel.sql(format(MEDIAN, ANSWER_SECONDS)))&.to_f&.round(1)
  end

  def answer_seconds_slowest
    answered.pick(Arel.sql("MAX(#{ANSWER_SECONDS})"))&.to_f&.round(1)
  end

  def searches = Tally.counted("searches", since: since)
  def searches_empty = Tally.counted("searches_empty", since: since)

  def tool_calls = called.count
  def tool_calls_refused = called.where(status: "denied").count
  def tool_calls_failed = called.where(status: "error").count

  def tool_median_ms
    called.where.not(duration_ms: nil).pick(Arel.sql(format(MEDIAN, "audit_events.duration_ms")))&.round
  end

  def tool_slowest_ms = called.maximum(:duration_ms)

  def plays = Play.since(since).count
  def seconds_played = Play.since(since).sum(:seconds).to_f.round
  def added = Feed.where(type: Feed::LISTED, created_at: since..).count
  def parked = Analysis.parked.count
  def parked_oldest_at = Analysis.parked.minimum(:updated_at)
  def unsummarized = Feed.unsummarized.count

  private

    def asked
      Analysis.where(cause: "ask", created_at: since..)
              .where("analyses.steps -> 'answer' -> 'result' ->> 'reason' IS DISTINCT FROM ?", AskSession::HOSTED)
    end

    def answered
      asked.where(status: "done").where.not(finished_at: nil)
    end

    def reason_is(reason)
      [ "analyses.steps -> 'answer' -> 'result' ->> 'reason' = ?", reason ]
    end

    def called
      AuditEvent.where(channel: "mcp", created_at: since..)
    end
end
