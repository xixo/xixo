# frozen_string_literal: true

module Mutations
  class SaveFeed < BaseMutation
    argument :id, ID, required: false, description: "Left off, a feed is created."
    argument :key, String, required: false, description: "Its address, as /buy."
    argument :title, String, required: false
    argument :prompt, String, required: false
    argument :turns, Integer, required: false
    argument :timeout, Integer, required: false,
             description: "Seconds an analysis of it may run, from a minute to a day. Null gets the default."
    argument :interval, Integer, required: false,
             description: "Seconds between runs. Zero or null runs it only by hand."
    argument :view, Types::ViewInput, required: false,
             description: "Makes the address a view: it lists what a type, a search, and a slice pick out of the " \
                          "catalog, instead of what runs connect to it. A view has no prompt and no schedule."

    argument :space_id, ID, required: false,
             description: "Makes the address the charter of a space, the folder resource with this id. Its prompt " \
                          "says how the space is organized, and each run proposes moves for a person to approve. " \
                          "Only an administrator writes a charter."

    argument :organizes, Boolean, required: false,
             description: "For a charter: true lets its moves start as it proposes them, up to the caps. False, the " \
                          "default, leaves every proposal for a person."
    argument :moves_per_run, Integer, required: false, description: "For a charter that organizes: the most files one run moves. Null gets 20."
    argument :bytes_per_run, GraphQL::Types::BigInt, required: false,
             description: "For a charter that organizes: the most bytes one run moves. Null gets 2 GB."
    argument :layout, String, required: false,
             description: "For a charter: year, month, or day places each move under the folder the charter names by " \
                          "the file's own date, as 2026, 2026/03, or 2026/03/14. Empty places it in the folder itself."

    field :feed, Types::FeedType, null: true

    def resolve(id: nil, key: nil, title: nil, prompt: nil, turns: nil, interval: nil, view: nil, space_id: nil, **given)
      feed = id ? feed!(id) : Feed.new(type: Feed::ADDRESS)
      administering! if feed.charter?
      chartered(feed, space_id) if space_id
      feed.key = addressed(key) if key.present?
      feed.title = title if title
      feed.key ||= addressed(title)
      feed.timeout = given[:timeout] if given.key?(:timeout)
      feed.view = viewed(view) if view

      refused("a view has no prompt") if feed.view? && prompt.present?
      refused(feed.errors.full_messages.join(", ")) unless feed.save

      settle(feed, prompt: prompt, turns: turns, interval: interval, **given.slice(:organizes, :moves_per_run, :bytes_per_run, :layout)) unless feed.view?

      { feed: feed }
    end

    private

      def administering!
        context[:grant].administer!("writes a space's charter")
      rescue Grant::Denied => e
        refused(e.message)
      end

      def chartered(feed, space_id)
        administering!
        space = Resource::Filesystem.visible_to(context[:grant]).find_by(id: space_id)
        refused("no folder with id #{space_id} is a space") unless space&.space?

        feed.space = space
        feed.key ||= addressed("space-#{space.key}")
        feed.title ||= "Charter for #{space.name.presence || space.key}"
      rescue Grant::Denied => e
        refused(e.message)
      end

      def addressed(given)
        held = given.to_s.strip.downcase.parameterize

        held.start_with?("/") ? held : "/#{held}"
      end

      def viewed(given)
        narrowed = slice_of(given.slice)

        { "type" => given.type.presence, "query" => given.query.to_s.squish.presence,
          "slice" => (narrowed.stored unless narrowed.empty?) }.compact
      end

      def settle(feed, prompt:, turns:, interval:, **organizing)
        held = feed.schedule || feed.build_schedule(prompt: "")
        held.prompt = prompt if prompt
        held.turns = turns if turns
        held.interval = interval.to_i.positive? ? interval : nil
        held.speaks_for = context[:grant].speaks_for if feed.charter?
        refused("only a charter organizes") if organizing.any? && !feed.charter?
        held.organizes = organizing[:organizes] == true if organizing.key?(:organizes)
        held.moves_per_run = organizing[:moves_per_run].to_i.positive? ? organizing[:moves_per_run] : nil if organizing.key?(:moves_per_run)
        held.bytes_per_run = organizing[:bytes_per_run].to_i.positive? ? organizing[:bytes_per_run] : nil if organizing.key?(:bytes_per_run)
        held.layout = organizing[:layout].to_s if organizing.key?(:layout)

        refused(held.errors.full_messages.join(", ")) unless held.save
      end
  end
end
