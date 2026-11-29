# frozen_string_literal: true

module Mutations
  class ExportFeeds < BaseMutation
    argument :destination_id, ID, required: false,
             description: "Where to write. Left off, this tenant's default storage."
    argument :query, String, required: false
    argument :type, String, required: false
    argument :resource_id, ID, required: false
    argument :slice, Types::SliceInput, required: false,
             description: "Narrows the export the way the catalog's filter chips narrow the list."

    field :run, Types::RunType, null: false

    def resolve(destination_id: nil, query: nil, type: nil, resource_id: nil, slice: nil)
      destination = destination_id.present? ? resource!(destination_id) : Resource.default_storage
      refused("this tenant has no default storage resource") if destination.nil?
      refused("#{destination.key} is not storage") unless destination.storage?

      narrowed = slice_of(slice)
      selector = { "query" => query, "type" => type, "resource_id" => resource_id,
                   "slice" => (narrowed.settled unless narrowed.empty?) }.compact
                                                                        .merge("reader" => context[:grant].speaks_for)
      run = Run.start!(kind: "export", resource: destination, selector: selector)
      ExportItemsJob.perform_later(destination.tenant_id, destination.id, selector, run.id)

      { run: run }
    end
  end
end
