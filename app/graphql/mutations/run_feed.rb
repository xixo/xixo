# frozen_string_literal: true

module Mutations
  class RunFeed < BaseMutation
    argument :id, ID, required: true

    field :analysis, Types::AnalysisType, null: false

    def resolve(id:)
      feed = feed!(id)
      refused("#{feed.key} is a view, and a view has nothing to run") if feed.view?

      { analysis: feed.analyze!(cause: "manual") }
    end
  end
end
