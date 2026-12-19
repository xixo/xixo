# frozen_string_literal: true

module Types
  class EpisodeType < Types::BaseObject
    grants "xixo:catalog:read"

    description "One episode of a podcast, and how far the person signed in has listened."

    field :id, ID, null: false
    field :podcast_id, ID, null: false
    field :title, String, null: false
    field :description, String
    field :published_at, GraphQL::Types::ISO8601DateTime
    field :seconds, Float, description: "How long it plays, when the feed says."
    field :state, String, null: false,
          description: "listed, saving, saved, or failed. A saved episode has its audio on your storage."
    field :error, String, description: "Why its audio could not be saved."
    field :feed_id, ID, description: "The catalog item that holds its audio."
    field :audio, Types::ReferenceType, description: "The file to play. Null until it is saved."
    field :play_url, String, null: false,
          description: "Where to play it from. xixo streams an episode from its show until the audio is saved."
    field :place, Float, null: false, description: "How many seconds in to start again."
    field :finished, Boolean, null: false

    def feed_id = held&.id

    def audio
      hidden = context[:out_of_reach] ||= Resource.out_of_reach(context[:grant])
      originals = held&.references.to_a.select { |file| file.role == Reference::ORIGINAL && !hidden.include?(file.resource_id) }

      originals.find { |file| file.gone_at.nil? }
    end

    def play_url
      held = audio

      held ? "/references/#{held.id}/content" : "/episodes/#{object.id}/audio"
    end

    def place = listen ? listen.seconds : 0

    def finished = listen&.finished_at.present?

    private

      def held
        object.feed if object.feed&.readable_by?(context[:grant])
      end

      def listen
        @listen ||= dataloader.with(Sources::Listens, context[:grant].speaks_for).load(object.id)
      end
  end
end
