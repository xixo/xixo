# frozen_string_literal: true

module Mutations
  class OpenAsk < BaseMutation
    description "Gives a short-lived ticket that opens Claude or ChatGPT on a machine you linked, over the AskChannel. " \
                "A browser asks for a new one every minute while the program is on screen."

    argument :machine_id, ID, required: true
    argument :program, String, required: true, description: "claude or codex."

    argument :folder, String, required: false,
             description: "Opens it in dev mode in this folder, where it can run commands and change files. Only an " \
                          "administrator can, and only in a folder the machine turned dev mode on for."

    field :ticket, String, null: false

    def resolve(machine_id:, program:, folder: nil)
      machine = Resource::Machine.asked_by(context[:grant]).find { |held| held.id.to_s == machine_id.to_s } ||
                refused("no machine of yours with id #{machine_id} has Claude or ChatGPT")

      { ticket: machine.ticket!(program, context[:grant], folder: folder) }
    rescue Resource::Refused, Grant::Denied => e
      refused(e.message)
    end
  end
end
