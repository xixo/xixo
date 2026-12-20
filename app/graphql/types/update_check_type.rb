# frozen_string_literal: true

module Types
  class UpdateCheckType < Types::BaseObject
    grants "xixo:settings:read"

    description "What xixo tried for real once a new build had run for five minutes: the database, search, the job " \
                "queue, a test file read by the xixo server's xixo link, the default storage, and the default model server."

    field :version, String, null: false, description: "The build it checked, such as 0.7.0+1a2b3c4."
    field :started_at, String, null: false, description: "When the checks began."
    field :finished_at, String, description: "When the last check finished. Empty while they run."
    field :checks, [ Types::UpdateCheckLineType ], null: false, description: "Each check, in the order it ran."

    def started_at = object.started_at.utc.iso8601
    def finished_at = object.finished_at&.utc&.iso8601
  end
end
