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

    field :feed, Types::FeedType, null: true

    def resolve(id: nil, key: nil, title: nil, prompt: nil, turns: nil, interval: nil, view: nil, **given)
      feed = id ? feed!(id) : Feed.new(type: Feed::ADDRESS)
      administering! if feed.charter?
      feed.key = addressed(key) if key.present?
      feed.title = title if title
      feed.key ||= addressed(title)
      feed.timeout = given[:timeout] if given.key?(:timeout)
      feed.view = viewed(view) if view

      refused("a view has no prompt") if feed.view? && prompt.present?
      refused(feed.errors.full_messages.join(", ")) unless feed.save

      settle(feed, prompt: prompt, turns: turns, interval: interval) unless feed.view?

      { feed: feed }
    end

    private

      def administering!
        context[:grant].administer!("changes an organizer")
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

      def settle(feed, prompt:, turns:, interval:)
        held = feed.schedule || feed.build_schedule(prompt: "")
        held.prompt = prompt if prompt
        held.turns = turns if turns
        held.interval = interval.to_i.positive? ? interval : nil
        held.speaks_for = context[:grant].speaks_for if feed.charter?

        refused(held.errors.full_messages.join(", ")) unless held.save
      end
  end
end
