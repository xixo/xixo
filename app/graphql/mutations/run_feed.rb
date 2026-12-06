# frozen_string_literal: true

module Mutations
  class RunFeed < BaseMutation
    argument :id, ID, required: true

    field :analysis, Types::AnalysisType, null: false

    def resolve(id:)
      feed = feed!(id)
      refused("#{feed.key} is a view, and a view has nothing to run") if feed.view?

      context[:grant].administer!("runs a space's charter") if feed.charter?

      analysis = feed.analyze!(cause: "manual")
      analysis.update_columns(requested_by: context[:grant].speaks_for) if feed.charter? && context[:grant].speaks_for.present?

      { analysis: analysis }
    rescue Grant::Denied => e
      refused(e.message)
    end
  end
end
