# frozen_string_literal: true

module Sources
  class ThreadSizes < GraphQL::Dataloader::Source
    THREAD = "analyses.steps -> 'thread' -> 'result' -> 'ids'".freeze

    def initialize(subject)
      @subject = subject
    end

    def fetch(previews)
      wanted = previews.flat_map(&:thread_ids).uniq
      return previews.map { 1 } if wanted.empty?

      sharing = Analysis.settled.joins(:feed).merge(Feed.readable_to(@subject))
                        .where("jsonb_exists_any(#{THREAD}, ARRAY[?]::text[])", wanted)
                        .pluck(:feed_id, Arel.sql(THREAD))
                        .map { |feed_id, ids| [ feed_id, ids.is_a?(String) ? JSON.parse(ids) : Array(ids) ] }

      previews.map do |preview|
        mine = preview.thread_ids
        next 1 if mine.empty?

        sharing.filter_map { |feed_id, ids| feed_id if ids.intersect?(mine) }.uniq.size.clamp(1, nil)
      end
    end
  end
end
