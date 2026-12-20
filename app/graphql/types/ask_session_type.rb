# frozen_string_literal: true

module Types
  class AskSessionType < Types::BaseObject
    grants "xixo:resources:read"

    description "The session of Claude a note keeps, on the machine it ran on."

    field :id, ID, null: false, description: "The program's own id for the session."
    field :program, String, null: false
    field :machine_id, ID, null: false

    field :folder, String, description: "The folder it ran in, when it ran in dev mode."

    def machine_id = object.machine.id
  end
end
