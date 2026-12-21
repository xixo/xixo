module Mutations
  class RecordPlay < BaseMutation
    description "Records that the person signed in played a song, a video, a recording, or an episode. It counts " \
                "once they heard half of it or four minutes, whichever comes first, so a song skipped or dragged to " \
                "its end does not. Sending the same " \
                "key again updates that play and never counts it twice. Only that person can read their plays."

    argument :key, ID, required: true, description: "An id the player makes for this play, 8 to 64 letters, digits, or dashes."
    argument :track_id, ID, required: false, description: "The song played."
    argument :feed_id, ID, required: false, description: "The file played, for a video or a recording."
    argument :episode_id, ID, required: false, description: "The episode played."
    argument :started_at, GraphQL::Types::ISO8601DateTime, required: true
    argument :seconds, Float, required: true, description: "How many seconds were heard."
    argument :length, Float, required: false, description: "How long it is, in seconds, when the player knows."
    argument :finished, Boolean, required: false, default_value: false

    field :counted, Boolean, null: false, description: "Whether it counts as a play."

    def resolve(key:, started_at:, seconds:, finished:, track_id: nil, feed_id: nil, episode_id: nil, length: nil)
      subject = context[:grant].speaks_for.presence || refused("This token does not speak for a person.")
      refused("The key must be 8 to 64 letters, digits, or dashes.") unless key.match?(Play::KEY)
      refused("Name one song, file, or episode.") unless [ track_id, feed_id, episode_id ].compact.one?

      feed = track_id ? feed!(track!(track_id).feed_id) : (feed!(feed_id) if feed_id)
      episode = episode!(episode_id) if episode_id
      return { counted: false } unless Play.counts?(seconds: seconds, length: length)

      Play.record!(subject: subject, key: key, started_at: [ started_at, Time.current ].min, seconds: seconds,
                   finished: finished, feed: feed, episode: episode)
      { counted: true }
    end

    private

      def track!(id)
        Track.find_by(id: id) || raise(GraphQL::ExecutionError, "no song with id #{id}")
      end
  end
end
