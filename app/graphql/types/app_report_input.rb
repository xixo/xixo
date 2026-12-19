# frozen_string_literal: true

module Types
  class AppReportInput < Types::BaseInputObject
    description "An error one of xixo's apps caught in itself. Leave out names, search words, and addresses."

    argument :source, String, required: true, validates: { inclusion: { in: AppReport::APPS.keys } },
                              description: "The app: web for the web app, or ios for the phone app."
    argument :error_class, String, required: true, description: "The kind of error, such as TypeError."
    argument :message, String, required: false,
             description: "The error's message. xixo removes quoted text, paths, addresses, and credentials, and keeps 300 characters."
    argument :stack, [ Types::StackFrameInput ], required: false,
             description: "The code that led to the error, latest first. xixo keeps #{AppReport::MOST_FRAMES}."
    argument :version, String, required: false, description: "The build of the app. The web app leaves it out, and xixo records its own."
    argument :screen, String, required: false,
             description: "The route pattern the person was on, such as /podcasts/:id, without ids or search words."
    argument :platform, String, required: false, description: "The system and browser or phone model, with major versions only."
    argument :times, Integer, required: false, description: "How many times the app caught it since it last sent it. 1 by default."
    argument :first_at, GraphQL::Types::ISO8601DateTime, required: false, description: "When the app first caught it."
    argument :last_at, GraphQL::Types::ISO8601DateTime, required: false, description: "When the app last caught it."
  end
end
