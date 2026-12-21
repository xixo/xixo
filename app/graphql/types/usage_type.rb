# frozen_string_literal: true

module Types
  class UsageType < Types::BaseObject
    grants "xixo:settings:read"

    description "How the catalog has been used over the last 7 or 30 days: questions, searches, calls from agents, " \
                "what was added, and what waits. Counts cover everyone here, and nothing in them names a person " \
                "or a question."

    field :days, Integer, null: false, description: "The span the counts cover: 7 or 30 days."
    field :asks, Integer, null: false, description: "Questions asked, in the app or through an agent."
    field :asks_from_catalog, Integer, null: false, description: "Questions answered from what the catalog holds."
    field :asks_elsewhere, Integer, null: false,
          description: "Questions nothing in the catalog answered, so the answer came from the web or said so."
    field :asks_failed, Integer, null: false, description: "Questions that ended in an error."
    field :answer_seconds_median, Float, description: "The typical time from a question to its answer, in seconds."
    field :answer_seconds_slowest, Float, description: "The slowest answer, in seconds."
    field :searches, Integer, null: false, description: "Searches with words, in the app or through an agent. Paging through results counts once."
    field :searches_empty, Integer, null: false, description: "Searches that found nothing."
    field :tool_calls, Integer, null: false, description: "Calls agents made through MCP."
    field :tool_calls_refused, Integer, null: false, description: "Calls refused for want of a scope, a reach, or a budget."
    field :tool_calls_failed, Integer, null: false, description: "Calls that ended in an error."
    field :tool_median_ms, Integer, description: "The typical time a call took, in milliseconds."
    field :tool_slowest_ms, Integer, description: "The slowest call, in milliseconds."
    field :plays, Integer, null: false, description: "Songs, videos, recordings, and episodes played, by everyone here."
    field :seconds_played, Integer, null: false, description: "How long everyone here listened or watched, in seconds."
    field :added, Integer, null: false, description: "Files and notes that joined the catalog."
    field :parked, Integer, null: false, description: "Files waiting right now for a machine or a model server to read them."
    field :parked_oldest_at, GraphQL::Types::ISO8601DateTime, description: "Since when the longest-waiting file has waited."
    field :unsummarized, Integer, null: false, description: "Files read but never summarized, right now."
  end
end
