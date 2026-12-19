# frozen_string_literal: true

module Types
  class MeasureType < Types::BaseObject
    grants "xixo:settings:read"

    description "Something xixo counts about its own work each hour. No measure names a person, a file, or a question."

    field :name, String, null: false,
          description: "finished and failed count analyses. repeated counts the times a file was analyzed again within one hour. " \
                       "queued, running, and waiting are the analyses in each state, on average over the span. typical_seconds and slowest_seconds " \
                       "are the time from an analysis's start to its finish. model_calls, model_failures, and model_seconds are the " \
                       "calls to a model, the ones that failed, and the time for each call. queue_wait_seconds is the longest a " \
                       "background job has waited, left out on a server with several tenants."
    field :label, String, description: "The model, for a measure of calls to a model."
    field :points, [ Types::MeasurePointType ], null: false, description: "Its values, earliest first. A span xixo did not count is left out."
  end
end
