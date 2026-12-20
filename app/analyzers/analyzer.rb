module Analyzer
  class Failed < StandardError
    prepend Redaction::Message
  end

  class Waiting < StandardError
    prepend Redaction::Message

    attr_reader :kind, :machine

    def initialize(message = nil, kind: nil, machine: nil)
      super(message)
      @kind = kind
      @machine = machine
    end
  end

  class Unanswered < Waiting; end

  MODELS = "models".freeze
  PROMPTS_CHANGED_AT = Time.utc(2026, 9, 7).freeze

  def self.inferring(resource)
    yield
  rescue Resource::Offline => e
    raise Waiting.new(e.message, kind: MODELS, machine: serving(resource))
  rescue Resource::Unreachable => e
    raise Unanswered.new(e.message, kind: MODELS, machine: serving(resource))
  end

  def self.sharing(role, chosen, turn)
    pool = Resource.sharing_role(role, chosen: chosen)
    pool[turn.to_i % pool.size]
  end

  def self.inferring_shared(helper, chosen, &asked)
    inferring(helper) { asked.call(helper) }
  rescue Resource::Failed, Waiting
    raise if helper == chosen

    inferring(chosen) { asked.call(chosen) }
  end

  def self.answering?
    inference = Resource.for_role(:smart)
    return false if inference.nil? || inference.check_error.present?

    on = serving(inference)
    !on.is_a?(Resource::Machine) || on.connected?
  end

  def self.models_changed_at
    all.map(&:summary_role).uniq.filter_map { |role| Resource.for_role(role)&.updated_at }.max
  end

  def self.serving(resource)
    return nil if resource.nil?

    resource.try(:relayed_by) || resource
  end

  def self.all
    [
      Analyzer::Pdf, Analyzer::Image, Analyzer::Media, Analyzer::Page, Analyzer::Doc, Analyzer::Epub, Analyzer::Xlsx,
      Analyzer::Calendar, Analyzer::Pkpass, Analyzer::Email, Analyzer::Entry, Analyzer::Contact,
      Analyzer::Data, Analyzer::Text, Analyzer::Fallback
    ]
  end

  def self.for(feed, analysis: nil)
    class_for(feed).new(feed, analysis: analysis)
  end

  def self.class_for(feed)
    all.find { |analyzer| analyzer.handles?(feed) }
  end
end
