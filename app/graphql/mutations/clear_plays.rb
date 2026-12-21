module Mutations
  class ClearPlays < BaseMutation
    description "Clears everything the person signed in has played. Nobody else's plays change."

    field :cleared, Integer, null: false, description: "How many plays were cleared."

    def resolve
      subject = context[:grant].speaks_for.presence || refused("This token does not speak for a person.")

      { cleared: Play.of(subject).delete_all }
    end
  end
end
