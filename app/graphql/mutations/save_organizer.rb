# frozen_string_literal: true

module Mutations
  class SaveOrganizer < BaseMutation
    description "Sets up or changes the organizer of a folder a machine shares writable. Its prompt runs on a schedule, " \
                "every hour unless interval says otherwise, and proposes moves into the folder. Only an administrator " \
                "sets one up."

    argument :id, ID, required: false, description: "The organizer to change. Left off, one is set up for folderId."
    argument :folder_id, ID, required: false,
             description: "The folder to organize, when setting one up. A folder holds one organizer, so this changes " \
                          "the one it has."
    argument :prompt, String, required: true, description: "How the folder is organized, in your own words."
    argument :interval, Integer, required: false,
             description: "Seconds between runs, an hour or more. Zero runs it only by hand. Left off, it runs every hour."
    argument :runs_on_id, ID, required: false,
             description: "The model server the prompt runs on. Null runs it on the one analysis uses."
    argument :layout, String, required: false,
             description: "year, month, or day places each move by the file's own date, as 2026, 2026/03, or 2026/03/14."
    argument :moves_per_run, Integer, required: false, description: "The most files one run moves on its own. Null gets 20."
    argument :bytes_per_run, GraphQL::Types::BigInt, required: false,
             description: "The most bytes one run moves on its own. Null gets 2 GB."
    argument :from_id, ID, required: false,
             description: "A folder the organizer brings files in from. A read-only folder is copied from, and its " \
                          "originals stay where they are."

    field :organizer, Types::OrganizerType, null: false

    HOURLY = 1.hour.to_i

    def resolve(prompt:, id: nil, folder_id: nil, from_id: nil, **given)
      grant = context[:grant]
      grant.administer!("sets up an organizer")
      refused("prompt says how the folder is organized") if prompt.strip.empty?

      charter = id ? organizer!(id) : nil
      folder = charter&.space || folder!(folder_id)
      charter ||= Feed.find_by(space_id: folder.id)
      source = source!(from_id, folder) if from_id.present?
      folder.space!(true, grant: grant)

      charter ||= Feed.new(type: Feed::ADDRESS, space: folder, key: free_key(folder),
                           title: "Organizer for #{folder.name.presence || folder.key}")
      refused(charter.errors.full_messages.to_sentence) unless charter.save

      settle(charter, prompt.strip, given)
      charter.schedule.learned!(source.id) if source
      AuditEvent.record(
        channel: "graphql", action: "save_organizer", status: "ok", grant: grant, context: Current.audit,
        told: "#{id ? 'changed' : 'set up'} the organizer of #{folder.key}", feed: charter,
        arguments: { "folder" => folder.key, "interval" => charter.schedule.interval, "runs_on" => charter.schedule.runs_on&.key }
      )

      { organizer: charter }
    rescue Grant::Denied, Resource::Refused => e
      refused(e.message)
    end

    private

      def organizer!(id)
        Feed.readable_by(context[:grant]).where.not(space_id: nil).find_by(id: id) || refused("no organizer with id #{id}")
      end

      def folder!(id)
        refused("folderId names the folder to organize") if id.blank?

        Resource::Filesystem.visible_to(context[:grant]).find_by(id: id) || refused("no folder with id #{id}")
      end

      def source!(id, folder)
        source = Resource::Filesystem.visible_to(context[:grant]).find_by(id: id) || refused("no folder with id #{id}")
        refused("fromId names the organized folder itself") if source.id == folder.id
        refused("#{source.key} is not a folder a machine shares") if source.machine.nil?

        source
      end

      def free_key(folder)
        base = "/organize-#{folder.key.parameterize}"
        taken = Feed.where("key = ? OR key LIKE ?", base, "#{base}-%").pluck(:key).to_set

        return base unless taken.include?(base)

        "#{base}-#{(2..).find { |n| !taken.include?("#{base}-#{n}") }}"
      end

      def settle(charter, prompt, given)
        held = charter.schedule || charter.build_schedule(prompt: prompt)
        held.prompt = prompt
        held.speaks_for = context[:grant].speaks_for
        held.interval = given.key?(:interval) ? (given[:interval].to_i.positive? ? given[:interval] : nil) : (held.interval || (HOURLY unless held.persisted?))
        held.runs_on = runs_on(given[:runs_on_id]) if given.key?(:runs_on_id)
        held.layout = given[:layout].to_s if given.key?(:layout)
        held.moves_per_run = given[:moves_per_run].to_i.positive? ? given[:moves_per_run] : nil if given.key?(:moves_per_run)
        held.bytes_per_run = given[:bytes_per_run].to_i.positive? ? given[:bytes_per_run] : nil if given.key?(:bytes_per_run)

        refused(held.errors.full_messages.to_sentence) unless held.save
      end

      def runs_on(id)
        return nil if id.blank?

        Resource.capable_of(:inference).visible_to(context[:grant]).find_by(id: id) || refused("no model server with id #{id}")
      end
  end
end
