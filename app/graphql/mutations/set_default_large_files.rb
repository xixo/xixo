# frozen_string_literal: true

module Mutations
  class SetDefaultLargeFiles < BaseMutation
    description "Names the storage place where big files land: an upload the default storage is too small for " \
                "goes here instead."

    argument :id, ID, required: true

    field :resource, Types::ResourceType, null: false

    def resolve(id:)
      resource = resource!(id)
      administers!
      refused("#{resource.key} is not storage") unless resource.storage?

      { resource: resource.make_default_large_files! }
    end
  end
end
