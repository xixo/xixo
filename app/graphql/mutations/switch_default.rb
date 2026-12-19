# frozen_string_literal: true

module Mutations
  class SwitchDefault < BaseMutation
    argument :key, String, required: true, description: "The default to change, such as `weather`."
    argument :on, Boolean, required: true,
             description: "On attaches it for everyone, or brings back the one put away last. Off puts away " \
                          "every one attached for everyone."

    field :default, Types::SetupDefaultType, null: false

    def resolve(key:, on:)
      administers!
      default = Resource::Defaults.switch!(key, on)
      default.held&.check

      AuditEvent.record(
        channel: "graphql", action: "switch_default", status: "ok",
        grant: context[:grant], context: Current.audit,
        told: "turned #{default.name} #{on ? 'on' : 'off'}",
        arguments: { "key" => default.key, "on" => on }
      )

      { default: default }
    rescue Resource::Refused => e
      refused(e.message)
    end
  end
end
