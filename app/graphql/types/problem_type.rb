# frozen_string_literal: true

module Types
  class ProblemType < Types::BaseObject
    grants "xixo:settings:read"

    description "Something that went wrong inside xixo: an error it caught, or a check that found work standing still. " \
                "xixo opens and closes problems itself."

    field :id, ID, null: false
    field :kind, String, null: false, description: "error for one xixo caught, check for one a regular check found."
    field :title, String, null: false, method: :headline,
          description: "What went wrong, in a few words. The error's class and place until a model has explained it."
    field :cause, String, description: "The likely cause. Empty until a model has explained an error."
    field :advice, String, description: "What to check or do. Empty until a model has explained an error."
    field :explained_by, String, description: "The model that wrote the title, cause, and advice. Empty for a check."
    field :error_class, String, description: "The class of the error. Empty for a check."
    field :source, String, null: false, description: "Where it happened: server, web for the web app, or ios for the phone app."
    field :screen, String, description: "The screen of the web or phone app it happened on, as a pattern without ids. Empty for the server."
    field :platform, String, description: "The system and browser or phone model of the app it happened in. Empty for the server."
    field :message, String, description: "The error's message, without quoted text, paths, and credentials."
    field :place, String, description: "The file, line, and method in xixo that raised it."
    field :stack, [ String ], null: false,
                              description: "The code that led to an error in the web or phone app, latest first. Empty for the server."
    field :version, String, description: "The build it last happened on."
    field :times, Integer, null: false, description: "How many times an error was caught, or a check found the trouble again."
    field :first_at, String, null: false, description: "When it first happened."
    field :last_at, String, null: false, description: "When it last happened."
    field :closed_at, String, description: "When xixo closed it: an error after a day without it, a check once it passes."

    def source = object.app || "server"
    def stack = object.stack.map { |frame| AppReport.place_of(frame) }
    def first_at = object.first_at.utc.iso8601
    def last_at = object.last_at.utc.iso8601
    def closed_at = object.closed_at&.utc&.iso8601
  end
end
