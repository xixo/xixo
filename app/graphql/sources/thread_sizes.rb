# frozen_string_literal: true

module Sources
  class ThreadSizes < GraphQL::Dataloader::Source
    def initialize(subject)
      @subject = subject
    end

    def fetch(previews)
      wanted = previews.flat_map(&:thread_ids).uniq
      return previews.map { 1 } if wanted.empty?

      holders = Hash.new { |held, id| held[id] = [] }
      Feed.readable_to(@subject).in_threads(wanted).pluck(:id, :thread_ids).each do |feed_id, ids|
        ids.each { |id| holders[id] << feed_id }
      end

      previews.map { |preview| holders.values_at(*preview.thread_ids).flatten.uniq.size.clamp(1, nil) }
    end
  end
end
