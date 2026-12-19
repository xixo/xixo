# frozen_string_literal: true

module Mutations
  class SaveEpisode < BaseMutation
    description "Saves the audio of one episode to your storage."

    argument :id, ID, required: true

    field :episode, Types::EpisodeType, null: false

    def resolve(id:)
      refused("There is no storage to save episodes to. Attach storage on Resources.") unless Resource.stores.exists?

      { episode: episode!(id).save_audio! }
    end
  end
end
