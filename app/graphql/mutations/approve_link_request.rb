# frozen_string_literal: true

module Mutations
  class ApproveLinkRequest < BaseMutation
    description "Approves a machine asking to link up, with the plan xixo made from its description. xixo hands " \
                "xixo link on it a single-use enrollment token for masks, and the machine shows up once it enrolls. " \
                "An administrator approves any request. Anyone else gives the code the machine shows, becomes the " \
                "machine's only operator, and gets a machine that catalogs its folders and does nothing else. That machine is theirs: an administrator sees it and removes it, and reaches nothing on it."

    argument :id, ID, required: true
    argument :off, [ String ], required: false,
             description: "The lines of the plan to leave off: catalog, extract, or models. The rest start on."
    argument :code, String, required: false,
             description: "The code the machine shows. Anyone but an administrator must give it."

    field :request, Types::LinkRequestType, null: false

    def resolve(id:, off: [], code: nil)
      held = LinkRequest.find_by(id: id) || refused("no machine is asking to link up with id #{id}")
      held.approve!(context[:grant], off: off, code: code)
      noted(held, "approve_link_request", "approved #{held.hostname} to link up#{" without #{off.to_sentence}" if off.any?}")

      { request: held }
    rescue Grant::Denied, LinkRequest::Refused, Resource::Failed => e
      refused(e.message)
    end

    private

      def noted(held, action, told)
        AuditEvent.record(
          channel: "graphql", action: action, status: "ok", grant: context[:grant], context: Current.audit,
          told: told, arguments: { "hostname" => held.hostname, "code" => held.user_code }
        )
      end
  end
end
