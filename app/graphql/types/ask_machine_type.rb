# frozen_string_literal: true

module Types
  class AskMachineType < Types::BaseObject
    grants "xixo:resources:read"

    description "A machine you linked that has Claude or ChatGPT installed."

    field :id, ID, null: false
    field :key, String, null: false
    field :name, String, null: false
    field :programs, [ String ], null: false, description: "The programs found on the machine: claude, codex, or both."
    field :on, Boolean, null: false, method: :asks_on?,
          description: "Whether asking is turned on. It starts off, and only a command run on the machine turns it on."
    field :connected, Boolean, null: false, method: :connected?, description: "Whether xixo link is connected to xixo now."
    field :turn_on, String, null: false, description: "The command that turns asking on, to run on the machine."

    field :dev_folders, [ String ], null: false,
          description: "The folders dev mode is on for. Empty for anyone but an administrator."
    field :turn_on_dev, String, null: false,
          description: "The command that turns dev mode on, to run on the machine with a folder in place of FOLDER."

    def dev_folders = context[:grant].administers? ? object.dev_folders : []
    def turn_on_dev = Resource::Machine::Asks::TURN_ON_DEV
    def name = object.name.presence || object.key
    def turn_on = Resource::Machine::Asks::TURN_ON
  end
end
