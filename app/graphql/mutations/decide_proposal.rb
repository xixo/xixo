# frozen_string_literal: true

module Mutations
  class DecideProposal < BaseMutation
    description "Approves or declines a move a space's charter proposed. An approval starts a move run, which copies " \
                "the file into the space, checks the hashes, and removes the original. Approving a twin removes the " \
                "copy outside the space at once, after the machine checks its bytes. Needs xixo:resources:command " \
                "and an operator of both machines."

    argument :id, ID, required: true
    argument :approve, Boolean, required: true

    field :proposal, Types::ProposalType, null: false

    def resolve(id:, approve:)
      context[:grant].permit!("xixo:resources:command")
      proposal = Proposal.visible_to(context[:grant]).find_by(id: id) || refused("no proposal with id #{id}")

      approve ? proposal.approve!(context[:grant]) : proposal.decline!(context[:grant])
      AuditEvent.record(
        channel: "graphql", action: "decide_proposal", status: "ok", grant: context[:grant], context: Current.audit,
        told: "#{approve ? 'approved' : 'declined'} #{proposal.twin? ? 'removing the copy of' : 'moving'} " \
              "#{proposal.feed.title.presence || proposal.feed.key} #{proposal.twin? ? 'outside' : 'into'} #{proposal.space.key}",
        feed: proposal.feed, arguments: { "proposal" => proposal.id.to_s, "space" => proposal.space.key, "kind" => proposal.kind,
                                          "into" => proposal.into, "approve" => approve }
      )

      { proposal: proposal }
    rescue Grant::Denied, Resource::Refused, ArgumentError => e
      refused(e.message)
    end
  end
end
