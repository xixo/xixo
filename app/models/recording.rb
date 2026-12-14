class Recording
  TAG = "voice memo".freeze
  FOLDER = "Voice Memos".freeze
  SPOKEN = "spoken by Voice Memos".freeze

  attr_reader :duration, :recorded_at, :transcript, :folder, :deleted, :memo

  def self.of(feed)
    analysis = feed.analysis
    probe = analysis&.step_result("probe")
    return nil unless probe.is_a?(Hash) && Array(probe["streams"]).any? { |stream| stream.is_a?(Hash) && stream["type"] == "audio" }

    new(feed, analysis, probe)
  end

  def self.memo_path?(path)
    path.to_s.split("/").include?(FOLDER)
  end

  def self.memo?(feed)
    held = feed.analysis&.step_result("memo")
    return true if held.is_a?(Hash)
    return true if feed.references.any? { |reference| memo_path?(reference.locator_key) }

    feed.tags.any? { |tag| tag.key.casecmp?(TAG) }
  end

  def self.file!(feed, path)
    return unless memo_path?(path)

    feed.connect!(Feed.tag!(TAG))
  end

  def initialize(feed, analysis, probe)
    held = analysis.step_result("memo")
    held = {} unless held.is_a?(Hash)

    @duration = [ held["duration"], probe["duration"] ].find { |value| value.is_a?(Numeric) && value.positive? }&.to_f
    @recorded_at = moment(held["recorded_at"]) || moment(probe["date"])
    @transcript = analysis.step_result("transcript").presence
    @folder = held["folder"].presence
    @deleted = held["deleted"] == true
    @memo = self.class.memo?(feed)
  end

  private

    def moment(value)
      return nil if value.blank?

      Time.zone.parse(value.to_s)
    rescue ArgumentError
      nil
    end
end
