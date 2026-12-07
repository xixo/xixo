# frozen_string_literal: true

module Mutations
  class UndoProposal < BaseMutation
    description "Sends a file an approved proposal moved back to the folder it came from, within 30 days of the " \
                "approval and while the file still lives in the organized folder. It starts a move run the other way. Needs " \
                "xixo:resources:command and an operator of both machines."

    argument :id, ID, required: true

    field :proposal, Types::ProposalType, null: false

    def resolve(id:)
      context[:grant].permit!("xixo:resources:command")
      proposal = Proposal.visible_to(context[:grant]).find_by(id: id) || refused("no proposal with id #{id}")

      proposal.undo!(context[:grant])
      AuditEvent.record(
        channel: "graphql", action: "undo_proposal", status: "ok", grant: context[:grant], context: Current.audit,
        told: "sent #{proposal.feed.title.presence || proposal.feed.key} back to #{proposal.from_resource&.key}",
        feed: proposal.feed, arguments: { "proposal" => proposal.id.to_s, "space" => proposal.space.key,
                                          "from" => proposal.from_resource&.key, "path" => proposal.from_path }
      )

      { proposal: proposal }
    rescue Grant::Denied, Resource::Refused, ArgumentError => e
      refused(e.message)
    end
  end
end
