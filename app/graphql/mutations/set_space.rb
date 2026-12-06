# frozen_string_literal: true

module Mutations
  class SetSpace < BaseMutation
    description "Makes a folder a machine shares writable into xixo's space, or takes that back. A space is a folder " \
                "xixo organizes: a charter proposes moves into it, and a person approves them. The machine must share " \
                "the folder writable and keep files. Only an administrator changes this."

    argument :id, ID, required: true
    argument :space, Boolean, required: true, description: "True makes the folder a space. False stops organizing it."

    field :resource, Types::ResourceType, null: false

    def resolve(id:, space:)
      folder = resource!(id)
      refused("#{folder.key} is not a folder a machine shares") unless folder.is_a?(Resource::Filesystem) && folder.machine

      folder.space!(space, grant: context[:grant])
      AuditEvent.record(
        channel: "graphql", action: "set_space", status: "ok", grant: context[:grant], context: Current.audit,
        told: space ? "made #{folder.key} xixo's space" : "stopped organizing #{folder.key}",
        arguments: { "key" => folder.key, "space" => space }
      )

      { resource: folder }
    rescue Grant::Denied, Resource::Refused => e
      refused(e.message)
    end
  end
end
