# frozen_string_literal: true

module Mutations
  class SetFolderWritable < BaseMutation
    description "Asks the machine that shares a folder to share it writable, so files land in it and move into " \
                "it, or read-only again. xixo link rewrites its configuration and restarts there, and the folder " \
                "shows the change once the machine connects again. Only an administrator who operates the machine " \
                "asks, and a machine whose configuration turns writable_from_xixo off refuses."

    argument :id, ID, required: true
    argument :writable, Boolean, required: true,
             description: "Whether the machine shares the folder writable. False shares it read-only again."

    field :resource, Types::ResourceType, null: false

    def resolve(id:, writable:)
      folder = resource!(id)
      machine = folder.via
      refused("#{folder.key} is not a folder a machine shares") unless folder.is_a?(Resource::Filesystem) && machine.is_a?(Resource::Machine)

      machine.share!(folder, writable: writable, grant: context[:grant])
      AuditEvent.record(
        channel: "graphql", action: "set_folder_writable", status: "ok", grant: context[:grant],
        context: Current.audit,
        told: "asked #{machine.key} to share #{folder.key} #{writable ? 'writable' : 'read-only'}",
        arguments: { "key" => folder.key, "writable" => writable }
      )

      { resource: folder }
    rescue Resource::Refused => e
      refused(e.message)
    end
  end
end
