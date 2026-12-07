# frozen_string_literal: true

module Types
  class OrganizerType < Types::BaseObject
    grants "xixo:resources:read"

    description "A folder xixo organizes: a prompt that runs on a schedule, looks through the folder and the folders " \
                "the prompt names, and proposes moves into the folder. A move the model is sure of starts at once, " \
                "up to the caps. Every other move, and every removal of a duplicate, waits for a person."

    field :id, ID, null: false
    field :key, String, null: false, description: "The address that holds the prompt and its runs."
    field :folder, Types::ResourceType, null: false, description: "The folder it organizes."
    field :prompt, String, null: false, description: "How the folder is organized, in a person's own words."
    field :interval, Integer, description: "Seconds between runs. Null when it only runs by hand."
    field :next_run_at, GraphQL::Types::ISO8601DateTime
    field :ran_at, GraphQL::Types::ISO8601DateTime
    field :paused, Boolean, null: false
    field :running, Boolean, null: false, description: "Whether a run is going now."
    field :failure, String, description: "Why the last run failed, when it did."
    field :runs_on, Types::ResourceType,
          description: "The model server the prompt runs on. Null runs it on the one analysis uses."
    field :layout, String, null: false,
          description: "year, month, or day places each move under the folder the model names by the file's own date, " \
                       "as 2026, 2026/03, or 2026/03/14. Empty places it in the folder itself."
    field :moves_per_run, Integer, null: false, description: "The most files one run moves on its own."
    field :bytes_per_run, GraphQL::Types::BigInt, null: false, description: "The most bytes one run moves on its own."
    field :sources, [ String ], null: false,
          description: "The keys of the other folders it has looked through. A file that arrives in one is put to the " \
                       "prompt within minutes."
    field :waiting, Integer, null: false, description: "How many proposals wait for a person."

    def key = object.key
    def folder = object.space
    def schedule = object.schedule
    def prompt = schedule&.prompt.to_s
    def interval = schedule&.interval
    def next_run_at = schedule&.next_run_at
    def ran_at = schedule&.ran_at
    def paused = schedule&.paused? == true
    def runs_on = schedule&.runs_on
    def layout = schedule&.layout.to_s
    def moves_per_run = schedule&.moves_allowed || Schedule::MOVES_PER_RUN
    def bytes_per_run = schedule&.bytes_allowed || Schedule::BYTES_PER_RUN
    def sources = Resource.where(id: schedule&.source_ids.to_a).pluck(:key)
    def waiting = Proposal.open.visible_to(context[:grant]).where(space_id: object.space_id).count

    def running
      Analysis::OPEN.include?(latest&.status)
    end

    def failure
      latest&.status == "failed" ? latest.error.presence || "the last run failed" : nil
    end

    private

      def latest
        return @latest if defined?(@latest)

        @latest = object.analyses.reorder(id: :desc).first
      end
  end
end
