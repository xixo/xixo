# frozen_string_literal: true

module Mutations
  class PlayNext < BaseMutation
    description "Puts an episode at the top of the list of what plays next."

    argument :id, ID, required: true

    field :episode, Types::EpisodeType, null: false

    def resolve(id:)
      subject = context[:grant].speaks_for.presence || refused("This token does not speak for a person.")
      episode = episode!(id)
      Listen.next!(episode, subject)

      { episode: episode }
    end
  end
end
