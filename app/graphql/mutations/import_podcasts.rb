# frozen_string_literal: true

module Mutations
  class ImportPodcasts < BaseMutation
    description "Follows every show in an OPML file, which is how podcast apps export the shows you follow."

    argument :opml, String, required: true, description: "The text of the file."

    field :count, Integer, null: false, description: "How many shows the file lists that this xixo did not follow yet."

    def resolve(opml:)
      refused("There is no storage to save episodes to. Attach storage on Resources.") unless Resource.stores.exists?

      { count: Podcast::Import.new(opml).call }
    rescue Podcast::Source::Unreadable => e
      refused(e.message)
    end
  end
end
