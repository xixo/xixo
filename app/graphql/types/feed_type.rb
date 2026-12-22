# frozen_string_literal: true

module Types
  class FeedType < Types::BaseObject
    grants "xixo:catalog:read"

    SUMMARY = 400
    CONNECTED = 200

    field :id, ID, null: false
    field :type, String, null: false,
          description: "What it is, and how it renders: xixo:file, xixo:note, xixo:address, xixo:tag, xixo:mime."
    field :key, String, null: false,
          description: "Its name within its type — README.md, text/markdown, /buy."
    field :origin, String, null: false,
          description: "resource when synced from one, feed when an analysis minted it."
    field :title, String
    field :mime, String, description: "The content type of the bytes, when it has any."
    field :references, [ Types::ReferenceType ], null: false
    field :analyzed_at, GraphQL::Types::ISO8601DateTime
    field :note, String, description: "What you wrote about it, in your own words."
    field :expires_at, GraphQL::Types::ISO8601DateTime,
          description: "When it is forgotten, unless it is kept. Null for a feed that lasts forever."
    field :summary, String,
          description: "What a model made of it, or until one has, the start of its text. The text OCR " \
                       "reads off an image is never shown here."
    field :unsummarized, String,
          description: "Why a model has not written its summary: what a waiting pass waits for, the error its " \
                       "last try ended with, or what it lacked, such as a model that reads images. Empty once it " \
                       "has a summary."
    field :details, [ Types::DetailType ], null: false,
          description: "Everything its last analysis read out of it that has a name and a value, " \
                       "such as embedded metadata, dimensions, and document info, grouped by where it came from."
    field :recording, Types::RecordingType,
          description: "Its length, when it was recorded, and its transcript, for an audio or video file that was read."
    field :thumbnail_url, String
    field :track, Types::TrackType, description: "Its title, artist, and album, when xixo filed it as music."
    field :episode, Types::EpisodeType, description: "The podcast episode whose saved audio this is."
    field :created_at, GraphQL::Types::ISO8601DateTime, null: false

    field :connected_count, Integer, null: false
    field :connected, [ Types::FeedType ], null: false
    field :thread, [ Types::FeedType ], null: false,
          description: "The messages of an email's thread that this token can read, oldest first, this one " \
                       "included. Empty for anything that is not an email with others in its thread."
    field :sent_at, GraphQL::Types::ISO8601DateTime,
          description: "When an email says it was sent."
    field :email, Types::EmailPreviewType,
          description: "Who sent an email, its subject, its first words, and when it was sent. Null for anything else."
    field :message, Types::EmailMessageType,
          description: "An email ready to read, with its HTML cleaned. Null for anything else." do
      argument :remote_images, Boolean, required: false, default_value: false,
               description: "Load the images the email keeps on the web. Their senders can see when it was read."
    end
    field :tags, [ Types::FeedType ], null: false,
          description: "The tags it is filed under: those a person or agent chose, and those its analysis found in it. " \
                       "The tags most items share come first."
    field :mimes, [ Types::FeedType ], null: false,
          description: "The content types it was filed under, as feeds of their own."
    field :parent, Types::FeedType, description: "The file it was extracted from, when it was."
    field :children, [ Types::FeedType ], null: false,
          description: "What was extracted from it — the attachments of a message, the files of an archive."
    field :asked, Boolean, null: false,
          description: "A question someone asked the catalog, answered by its analyses."
    field :ask_session, Types::AskSessionType, grants: "xixo:resources:read",
          description: "The session of Claude this note keeps, when you can continue it on a machine you linked."
    field :staged, Boolean, null: false,
          description: "Uploaded, and still waiting for the pass to decide where it is stored."
    field :timeout, Integer,
          description: "Seconds an analysis of it may run, when someone set it. Null gets the default."
    field :time_allowed, Integer, null: false,
          description: "Seconds an analysis of it may run before it is cut off, unless the agent asks for more, " \
                       "and never more than a day."
    field :schedule, Types::ScheduleType
    field :space_id, ID, description: "For an organizer's address, the folder it organizes."
    field :view, Types::ViewType,
          description: "What this address picks out of the catalog, when it is a view instead of a feed that runs."
    field :analyses, [ Types::AnalysisType ], null: false

    def time_allowed = object.time_allowed.to_i

    def episode
      dataloader.with(Sources::EpisodeOf).load(object.id) if MimeType.audio?(object.mime.to_s)
    end

    def view = object.view? ? object.view.deep_symbolize_keys : nil

    def references
      hidden = context[:out_of_reach] ||= Resource.out_of_reach(context[:grant])

      object.references.reject { |reference| hidden.include?(reference.resource_id) }
    end

    def summary
      object.summary || EmailPreview.of(object)&.opening || excerpt
    end

    def excerpt
      passed = object.analysis
      said = passed&.step_result("text").presence
      said = object.note if said.blank?

      Citation.stripped(said).gsub(/[*`]+/, "").gsub(/[#>|\\]+/, " ").squish.truncate(SUMMARY).presence
    end

    def details
      Details.of(object.analysis)
    end

    def recording
      Recording.of(object)
    end

    def unsummarized
      settled = object.analysis
      return nil if settled&.summary

      parked_since(settled&.id || 0)&.waiting || settled&.unsummarized
    end

    def parked_since(id)
      return object.analyses.select { |held| held.parked? && held.id >= id }.last if object.analyses.loaded?

      object.analyses.parked.where(id: id..).last
    end

    def connected_count = object.connected.readable_by(context[:grant]).count

    def staged = object.staged?

    def asked = object.asked?

    def ask_session
      held = AskSession.of(object) if object.session

      held if held&.machine&.asked_by?(context[:grant])
    end

    def children
      object.children.readable_by(context[:grant]).for_rows.limit(CONNECTED)
    end

    def thread
      object.in_thread(context[:grant])
    end

    def email
      EmailPreview.of(object)
    end

    def message(remote_images:)
      return unless object.mime == EmailPreview::MIME

      EmailReading.of(object, context[:grant], remote: remote_images)
    rescue EmailReading::Unreadable => e
      raise GraphQL::ExecutionError, e.message
    end

    def connected
      object.connected.readable_by(context[:grant]).for_rows.order(created_at: :desc).limit(CONNECTED)
    end

    def tags
      object.tags.by_use.for_rows
    end

    def mimes
      object.mimes.order(:key).for_rows
    end

    def analyses
      object.analyses.newest_first.limit(20)
    end

    def thumbnail_url
      show = episode&.podcast_id
      art = dataloader.with(GraphQL::Dataloader::ActiveRecordSource, Podcast.listed).load(show)&.art_url if show
      return art if art

      thumbnail = object.references.find { |held| held.role == Reference::THUMBNAIL } ||
                  object.references.find { |held| held.role == Reference::PREVIEW }

      "/references/#{thumbnail.id}/content" if thumbnail
    end
  end
end
