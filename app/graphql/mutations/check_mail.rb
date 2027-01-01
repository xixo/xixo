# frozen_string_literal: true

module Mutations
  class CheckMail < BaseMutation
    description "Starts a sync of every mailbox the token can reach, so new email arrives before its schedule is due."

    RECENT = 30.seconds

    field :runs, [ Types::RunType ], null: false,
          description: "The syncs this started. A mailbox that is syncing already, or that synced in the last 30 seconds, starts none."

    def resolve
      mailboxes = Resource::Imap.visible_to(context[:grant]).reject(&:internal?)
      due = mailboxes.reject { |mailbox| mailbox.synced_at&.after?(RECENT.ago) }

      { runs: due.filter_map { |mailbox| mailbox.sync! || nil } }
    end
  end
end
