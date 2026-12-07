# frozen_string_literal: true

module Mutations
  class RemoveOrganizer < BaseMutation
    description "Stops organizing a folder. The prompt and its runs are deleted, and the proposals still waiting are " \
                "declined. Files it already moved stay where they are. Only an administrator removes one."

    argument :id, ID, required: true

    field :removed, Boolean, null: false

    def resolve(id:)
      grant = context[:grant]
      grant.administer!("removes an organizer")
      charter = Feed.readable_by(grant).where.not(space_id: nil).find_by(id: id) || refused("no organizer with id #{id}")
      folder = charter.space

      Proposal.open.where(space_id: folder.id).update_all(status: "declined", decided_by: grant.speaks_for, decided_at: Time.current,
                                                          updated_at: Time.current)
      charter.destroy!
      folder.space!(false, grant: grant)
      AuditEvent.record(
        channel: "graphql", action: "remove_organizer", status: "ok", grant: grant, context: Current.audit,
        told: "stopped organizing #{folder.key}", arguments: { "folder" => folder.key }
      )

      { removed: true }
    rescue Grant::Denied, Resource::Refused => e
      refused(e.message)
    end
  end
end
