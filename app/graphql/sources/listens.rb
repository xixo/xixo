# frozen_string_literal: true

module Sources
  class Listens < GraphQL::Dataloader::Source
    def initialize(subject)
      @subject = subject
    end

    def fetch(ids)
      held = Listen.where(subject: @subject, episode_id: ids).index_by(&:episode_id)

      ids.map { |id| held[id] }
    end
  end
end
