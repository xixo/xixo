# frozen_string_literal: true

module Mutations
  class ReportProblems < BaseMutation
    description "Sends errors an app caught in itself to xixo, which adds them to problems. Anyone signed in can send them, " \
                "up to #{AppReport::MOST_AN_HOUR} an hour. An agent cannot. Only an administrator can read them."

    argument :reports, [ Types::AppReportInput ], required: true,
                                                  description: "The errors. xixo takes the first #{AppReport::MOST_SENT}."

    field :taken, Integer, null: false, description: "How many xixo took. The rest were over a limit."

    def resolve(reports:)
      { taken: AppReport.take!(reports.map(&:to_h), grant: context[:grant]) }
    end
  end
end
