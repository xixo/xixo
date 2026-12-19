# frozen_string_literal: true

module Types
  class MeasurePointType < Types::BaseObject
    grants "xixo:settings:read"

    description "A measure over one span of time."

    field :at, String, null: false, description: "When the span starts."
    field :value, Float, null: false, description: "The value over the span."

    def at = object.at.iso8601
  end
end
