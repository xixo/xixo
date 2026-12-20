# frozen_string_literal: true

module Mutations
  class KeepPlace < BaseMutation
    description "Remembers how far the person signed in has listened to an episode."

    argument :episode_id, ID, required: true
    argument :seconds, Float, required: true
    argument :finished, Boolean, required: false, default_value: false

    field :episode, Types::EpisodeType, null: false

    def resolve(episode_id:, seconds:, finished:)
      subject = context[:grant].speaks_for.presence || refused("This token does not speak for a person.")
      episode = episode!(episode_id)
      Listen.keep!(episode, subject, seconds: seconds, finished: finished)
      episode.read_later! if episode.read_tries.zero? && (episode.chapters_url.present? || episode.transcript_url.present?)

      { episode: episode }
    end
  end
end
