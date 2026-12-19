# frozen_string_literal: true

module Types
  class HealthType < Types::BaseObject
    grants "xixo:settings:read"

    description "Whether xixo works now, and how it has done over time."

    field :checks, [ Types::HealthCheckType ], null: false, description: "What xixo needs to work, checked as this is asked."
    field :measures, [ Types::MeasureType ], null: false, description: "What xixo counted over the days asked for."
  end
end
