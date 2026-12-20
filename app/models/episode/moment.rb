class Episode
  class Moment < ApplicationRecord
    include TenantScoped

    self.table_name = "episode_moments"

    LENGTH = 15.0
    LETTERS = 240
    MOST = 20_000
    FOUND = 30
    MOST_TERM = 200
    ENDED = /[.!?…]["')\]]?\z/
    SPOKEN = /\A\[(\d+):(\d\d):(\d\d)\] (.+)\z/
    MATCHES = "to_tsvector('english'::regconfig, episode_moments.words) @@ websearch_to_tsquery('english'::regconfig, ?)".freeze

    Line = Data.define(:at, :till, :words)

    belongs_to :episode

    scope :in_order, -> { order(:at, :id) }

    def self.saying(term, grant, podcast_id: nil)
      said = term.to_s.squish.first(MOST_TERM)
      return none if said.empty?

      found = joins(:episode).merge(Episode.heard_by(grant)).where(MATCHES, said)
      found = found.where(episodes: { podcast_id: podcast_id }) if podcast_id
      found.includes(episode: :podcast).order(Arel.sql("episodes.published_at DESC NULLS LAST"), "episode_moments.at").limit(FOUND)
    end

    def self.replace!(episode, lines)
      held = joined(lines).first(MOST)
      now = held.map { |line| line.to_h.merge(tenant_id: episode.tenant_id, episode_id: episode.id) }

      transaction do
        where(episode_id: episode.id).delete_all
        now.each_slice(1000) { |rows| insert_all!(rows) }
      end
      held.size
    end

    def self.stamped(text)
      spoken = text.to_s.lines.filter_map do |line|
        held = SPOKEN.match(line.strip)
        [ (held[1].to_i * 3600) + (held[2].to_i * 60) + held[3].to_i, held[4] ] if held
      end

      spoken.each_with_index.map do |(at, words), index|
        after = spoken[index + 1]&.first || (at + (words.length / 14.0))
        Line.new(at: at.to_f, till: [ after.to_f, at.to_f ].max, words: words)
      end
    end

    def self.joined(lines)
      lines.sort_by(&:at).each_with_object([]) do |line, held|
        last = held.last
        words = line.words.to_s.squish
        next if words.empty?

        if last && !ENDED.match?(last.words) && line.till - last.at <= LENGTH && last.words.length + words.length < LETTERS
          held[-1] = Line.new(at: last.at, till: [ line.till, last.till ].max, words: "#{last.words} #{words}")
        else
          held << Line.new(at: line.at, till: line.till, words: words)
        end
      end
    end
  end
end
