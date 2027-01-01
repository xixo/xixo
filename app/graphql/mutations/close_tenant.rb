# frozen_string_literal: true

module Mutations
  class CloseTenant < BaseMutation
    description "Deletes this xixo for everyone in it. It stops answering at once. Its items, its settings, and the " \
                "files in the storage this server gave it are then erased, and nothing brings them back. Files on a " \
                "machine and in storage somebody attached stay where they are. Only an administrator deletes it, and " \
                "a xixo the server declares is refused."

    argument :confirm, String, required: true, description: "The name of this xixo, as its address spells it."

    field :closed, Boolean, null: false

    def resolve(confirm:)
      grant = context[:grant]
      grant.administer!("deletes this xixo")
      tenant = Current.tenant

      refused("type #{tenant.subdomain} to delete it") unless confirm.to_s.strip.casecmp?(tenant.subdomain)

      AuditEvent.record(
        channel: "graphql", action: "close_tenant", status: "ok", grant: grant, context: Current.audit,
        told: "deleted #{tenant.subdomain}", arguments: { "tenant" => tenant.subdomain }
      )
      Rails.logger.info("#{tenant.subdomain} was closed by #{grant.speaks_for}")
      tenant.close!

      { closed: true }
    rescue Grant::Denied, Tenant::Refused => e
      refused(e.message)
    end
  end
end
