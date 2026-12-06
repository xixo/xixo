class UpdateCheck < ApplicationRecord
  include TenantScoped

  KEPT = 20
  SETTLE = 5.minutes
  PARTS = %i[database search queue hub storage models].freeze

  validates :version, presence: true

  class << self
    def current
      held = SchemaRelease.version
      find_by(version: held) if held.present?
    end

    def due?
      held = SchemaRelease.version
      return false if held.blank? || current

      since = SchemaRelease.recorded.find { |release| release.version == held }&.at
      since.present? && Time.iso8601(since) <= SETTLE.ago
    rescue ArgumentError
      false
    end

    def run!
      held = SchemaRelease.version
      return if held.blank?

      create!(version: held, started_at: Time.current).tap(&:run!)
    rescue ActiveRecord::RecordNotUnique
      nil
    end
  end

  def run!
    health = Health.checks
    PARTS.each { |part| record!(part, *(health.key?(part) ? healthy(part, health[part]) : send(part))) }
    update!(finished_at: Time.current)
    self.class.where.not(id: self.class.order(started_at: :desc).limit(KEPT).select(:id)).delete_all
  end

  def failed? = checks.any? { |held| held["ok"] == false }

  private

    def record!(part, ok, says)
      update!(checks: checks + [ { "key" => part.to_s, "ok" => ok, "says" => says, "at" => Time.current.utc.iso8601 } ])
    end

    def healthy(part, ok)
      case part
      when :database then [ ok, ok ? "The database answered." : "The database did not answer." ]
      when :search then [ ok, ok ? "Search answered." : "Search did not answer." ]
      when :queue then [ ok, ok ? "No job waited more than ten minutes." : "A job has waited more than ten minutes." ]
      end
    end

    def hub
      machine = Resource::Machine.local
      return [ false, "Hub's xixo link has not enrolled." ] if machine.nil?
      return [ false, "Hub's xixo link is not connected." ] unless machine.connected?
      return [ false, "Hub has no readers, so it read no file." ] if machine.extractors.empty?

      told = Resource::Machine::Proof.read(machine)
      told["ok"] ? [ true, "Hub read a test file." ] : [ false, "Hub could not read a test file: #{told['error']}" ]
    end

    def storage
      answered(Resource.default_storage, "No storage takes drops.")
    end

    def models
      answered(Resource.default_inference, "No model server takes questions.")
    end

    def answered(resource, missing)
      return [ false, missing ] if resource.nil?

      resource.probe
      resource.reload
      return [ false, "#{called(resource)} is offline." ] if resource.offline?
      return [ false, "#{called(resource)} did not answer: #{resource.check_error}" ] if resource.check_error.present?

      [ true, "#{called(resource)} answered." ]
    rescue StandardError => e
      [ false, "#{called(resource)} did not answer: #{Resource.told(e)}" ]
    end

    def called(resource) = resource.name.presence || resource.key
end
