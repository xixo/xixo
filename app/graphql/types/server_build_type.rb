# frozen_string_literal: true

module Types
  class ServerBuildType < Types::BaseObject
    grants "xixo:settings:read"

    description "The build of xixo this server runs. Its operator chooses when it takes another."

    field :version, String, description: "The version this build names, such as 0.7.0+1a2b3c4. Empty in a build that carries no xixo link release."
    field :migration_note, String, description: "A sentence when the database holds migrations this build does not have, as it does after a rollback. " \
                       "Always empty on a server with several tenants, whose administrators do not run it."
    field :checked_after_update, Types::UpdateCheckType,
          description: "What xixo tried once the build it runs had run for five minutes. Empty until then."

    def version = SchemaRelease.version
    def migration_note = (SchemaRelease.migration_note if Rails.configuration.xixo.tenant.present?)
    def checked_after_update = UpdateCheck.current
  end
end
