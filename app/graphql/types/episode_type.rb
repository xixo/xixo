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
    field :podcast, Types::PodcastType, null: false
    field :gist, String, description: "What it says, for someone who has one minute. Null until a model has read it."
    field :chapters, [ Types::ChapterType ], null: false, description: "Its parts, from the show or from its notes."
    field :ads, [ Types::StretchType ], null: false,
          description: "Where a model heard advertising in the saved audio. Some can be missed or cut wrong."
    field :silences, [ Types::StretchType ], null: false, description: "Where the saved audio is silent for a second or more."
    field :moments, [ Types::EpisodeMomentType ], null: false, description: "Its transcript, in order. Empty until it has one."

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

    def podcast = dataloader.with(GraphQL::Dataloader::ActiveRecordSource, Podcast.listed).load(object.podcast_id)

    def ads = audio ? object.ads : []

    def silences = audio ? object.silences : []

    def moments
      object.feed_id && !held ? [] : object.moments.in_order
    end

    def gist
      object.gist unless object.feed_id && !held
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
