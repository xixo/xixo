# frozen_string_literal: true

module Types
  class QueryType < Types::BaseObject
    field :tenant, Types::TenantType, null: true, grants: "xixo:catalog:read"

    def tenant
      context[:tenant]
    end

    field :administrator, Boolean, null: false, grants: "xixo:resources:read",
          description: "Whether this token carries xixo:settings:admin, so it attaches, changes, and " \
                       "removes the resources everyone shares and chooses the defaults."

    def administrator
      context[:grant].administers?
    end

    field :closable, Boolean, null: false, grants: "xixo:resources:read",
          description: "Whether this token can delete this xixo. It takes an administrator, and a xixo the server " \
                       "declares is never deleted from inside."

    def closable
      context[:grant].administers? && Current.tenant.closable?
    end

    field :setup, Types::SetupType, null: false, grants: "xixo:resources:read",
          description: "What a new install still needs: storage, a model server, and an MCP client."

    def setup
      {}
    end

    field :server_build, Types::ServerBuildType, grants: "xixo:settings:read",
          description: "The build this server runs, and what xixo checked once it had run for five minutes. Empty for anyone but an administrator."

    def server_build
      {} if context[:grant].administers?
    end

    field :problems, [ Types::ProblemType ], grants: "xixo:settings:read",
          description: "What went wrong inside xixo, latest first. Empty for anyone but an administrator." do
      argument :closed, Boolean, required: false, description: "true lists the closed ones, kept for 30 days, instead of the open ones."
    end

    def problems(closed: false)
      return unless context[:grant].administers?

      (closed ? Problem.closed : Problem.open).newest_first.limit(Problem::MOST_SHOWN)
    end

    field :health, Types::HealthType, grants: "xixo:settings:read",
          description: "Whether xixo works now, and what it has counted about its own work. Empty for anyone but an administrator." do
      argument :days, Integer, required: false, validates: { inclusion: { in: Measure::STEPS.keys } },
                               description: "How far back the measures go: 1 by the hour, 7 by six hours, or 30 by the day. 1 by default."
    end

    def health(days: 1)
      Health::Report.new(days) if context[:grant].administers?
    end

    field :link_updates, Types::LinkUpdatesType, grants: "xixo:settings:read",
          description: "How xixo link on each machine is kept on the release this xixo ships. Empty for anyone but an administrator."

    def link_updates
      {} if context[:grant].administers?
    end

    field :usage, Types::UsageType, null: false, grants: "xixo:settings:read",
          description: "How the catalog has been used over the last 7 or 30 days." do
      argument :days, Integer, required: false, description: "7 or 30. Anything else reads as 7."
    end

    def usage(days: nil)
      Usage.new(days: days || Usage::DAYS.first)
    end

    field :organizers, [ Types::OrganizerType ], null: false, grants: "xixo:resources:read",
          description: "Every folder xixo organizes, with its prompt, its schedule, and how many proposals wait."

    def organizers
      Feed.readable_by(context[:grant]).where.not(space_id: nil).includes(:space, schedule: :runs_on).order(:id)
    end

    field :proposals, [ Types::ProposalType ], null: false, grants: "xixo:resources:read",
          description: "The moves an organizer proposed, newest first, open ones and the last decided ones." do
      argument :space_id, ID, required: true, description: "The folder the organizer organizes."
      argument :status, String, required: false, description: "Only proposals in this status."
    end

    def proposals(space_id:, status: nil)
      held = Proposal.visible_to(context[:grant]).where(space_id: space_id).newest_first.limit(200).includes(:feed, :run, :from_resource)
      held = held.where(status: status) if status.present?

      held.each(&:settle!)
    end

    field :settings, [ Types::SettingType ], null: false, grants: "xixo:settings:read"

    def settings
      grant = context[:grant]
      subject = grant.subject

      stored = Setting.where(subject: [ nil, subject ]).to_h { |held| [ [ held.key, held.subject ], held.value ] }

      Setting::LEVELS.flat_map { |level| Setting.at(level) }
                     .select { |definition| grant.permits?(definition.reads) }
                     .map do |definition|
        owner = definition.personal? ? subject : nil
        definition.to_h.merge(value: stored.fetch([ definition.key, owner ], definition.default))
      end
    end

    field :feed, Types::FeedType, null: true, grants: "xixo:catalog:read" do
      argument :id, ID, required: false
      argument :key, String, required: false, description: "An address, as /buy."
    end

    def feed(id: nil, key: nil)
      return readable.for_rows.find_by(id: id) if id.present?

      readable.for_rows.address(key) if key.present?
    end

    field :feeds, Types::FeedPageType, null: false, grants: "xixo:catalog:read" do
      argument :type, String, required: false
      argument :types, [ String ], required: false, description: "Any of these types, instead of one."
      argument :mime, String, required: false
      argument :resource_id, ID, required: false
      argument :tag, String, required: false,
               description: "A tag key, for everything connected to it."
      argument :connected_to, ID, required: false
      argument :sender, String, required: false,
               description: "Only email sent from this address. The page is ordered by when each message was sent."
      argument :top_level, Boolean, required: false,
               description: "Only what was not extracted from something else."
      argument :asked, Boolean, required: false,
               description: "true lists only the questions asked of the catalog. false leaves them out."
      argument :slice, Types::SliceInput, required: false,
               description: "Where it lives, its analysis state, its kind, and when it was added."
      argument :order, String, required: false,
               description: "newest, the default, lists the latest added first. oldest lists the earliest first. " \
                            "A page of only email is ordered by when each message was sent."
      argument :after, ID, required: false
      argument :limit, Integer, required: false
    end

    def feeds(type: nil, types: nil, mime: nil, resource_id: nil, tag: nil, connected_to: nil, sender: nil,
              top_level: false, asked: nil, slice: nil, order: nil, after: nil, limit: nil)
      if order.present? && !Page::ORDERS.include?(order)
        raise GraphQL::ExecutionError, "order is one of #{Page::ORDERS.join(', ')}, not #{order}"
      end

      scope = sliced(listed(types.presence || type, mime: mime, resource_id: resource_id, tag: tag,
                            connected_to: connected_to, top_level: top_level), slice)
      scope = asked ? scope.asked : scope.unasked unless asked.nil?
      scope = scope.where(sender: sender.strip.downcase) if sender.present?
      dated = sender.present? || slice_of(slice).kinds == [ "email" ]

      Page.of(scope.for_rows, after: after, limit: limit, order: order, dated: dated)
    end

    field :search, Types::FeedPageType, null: false, grants: "xixo:catalog:read" do
      argument :query, String, required: false
      argument :type, String, required: false
      argument :types, [ String ], required: false, description: "Any of these types, instead of one."
      argument :slice, Types::SliceInput, required: false,
               description: "Where it lives, its analysis state, its kind, and when it was added. A search " \
                            "narrowed this way ranks its best #{SearchIndex::CANDIDATES} matches."
      argument :after, ID, required: false,
               description: "How far into the matches to start. A search is walked by offset."
      argument :limit, Integer, required: false
    end

    def search(query: nil, type: nil, types: nil, slice: nil, after: nil, limit: nil)
      found = Feed.found(query, type: types.presence || type, from: after.to_i,
                                limit: (limit || Page::DEFAULT).to_i.clamp(1, Page::MAX), slice: slice_of(slice))
      Usage.searched(found) if query.present? && after.to_i.zero?

      found
    end

    field :slice_counts, Types::SliceCountsType, null: false, grants: "xixo:catalog:read",
          description: "How many feeds each choice of a slice would list, for the same listing or search the " \
                       "slice narrows. A search counts among its best #{SearchIndex::CANDIDATES} matches." do
      argument :query, String, required: false
      argument :types, [ String ], required: false
      argument :connected_to, ID, required: false
      argument :top_level, Boolean, required: false
      argument :slice, Types::SliceInput, required: false
    end

    def slice_counts(query: nil, types: nil, connected_to: nil, top_level: false, slice: nil)
      base = if query.present?
        found = SearchIndex.page(query, type: types.presence, limit: SearchIndex::CANDIDATES, from: 0)
        readable.where(id: found[:ids])
      else
        listed(types.presence, connected_to: connected_to, top_level: top_level)
      end

      slice_of(slice).counts(base)
    end

    field :todo_lists, [ Types::TodoListType ], null: false, grants: "xixo:catalog:read",
          description: "The todo lists of the person signed in, \"To do\" first, then by title."

    def todo_lists
      TodoList.visible_to(context[:grant]).in_order
    end

    field :senders, [ Types::SenderType ], null: false, grants: "xixo:catalog:read",
          description: "The addresses email in the catalog was sent from, the one heard from last first." do
      argument :limit, Integer, required: false, default_value: Sender::MOST
    end

    def senders(limit:)
      Sender.heard_by(context[:grant], limit: limit)
    end

    field :albums, [ Types::AlbumType ], null: false, grants: "xixo:catalog:read",
          description: "The albums the person signed in can play, by artist, then by year." do
      argument :limit, Integer, required: false, default_value: Album::MOST
    end

    def albums(limit:)
      Album.heard_by(context[:grant], limit: limit)
    end

    field :album, Types::AlbumType, grants: "xixo:catalog:read",
          description: "One album and its tracks, by the key a track or the albums list gives." do
      argument :key, ID, required: true
    end

    def album(key:)
      Album.find(key, context[:grant])
    end

    field :shows, [ Types::ShownType ], null: false, grants: "xixo:catalog:read",
          description: "The movies or the TV shows the person signed in can watch, by title." do
      argument :kind, String, required: true, description: "movie or episode."
      argument :limit, Integer, required: false, default_value: Shown::MOST
    end

    def shows(kind:, limit:)
      raise GraphQL::ExecutionError, "kind must be movie or episode" unless Video::KINDS.include?(kind)

      Shown.listed(context[:grant], kind: kind, limit: limit)
    end

    field :shown, Types::ShownType, grants: "xixo:catalog:read",
          description: "One movie or TV show and its files, by the key the shows query gives." do
      argument :key, ID, required: true
    end

    def shown(key:)
      Shown.find(key, context[:grant])
    end

    field :watches, [ Types::WatchType ], null: false, grants: "xixo:catalog:read",
          description: "How far the person signed in has watched these videos. A video never started is left out." do
      argument :feed_ids, [ ID ], required: true, description: "The catalog items to ask about, #{Watch::MOST} at most."
    end

    def watches(feed_ids:)
      subject = context[:grant].speaks_for.presence
      return [] if subject.nil?

      seen = Feed.readable_by(context[:grant]).where(id: feed_ids.first(Watch::MOST)).select(:id)
      Watch.where(subject: subject, feed_id: seen).order(:feed_id)
    end

    field :podcasts, [ Types::PodcastType ], null: false, grants: "xixo:catalog:read",
          description: "The shows this xixo follows, and the ones with saved episodes, by title."

    def podcasts
      Podcast.kept.listed.by_title
    end

    field :podcast, Types::PodcastType, grants: "xixo:catalog:read" do
      argument :id, ID, required: true
    end

    def podcast(id:)
      Podcast.listed.find_by(id: id)
    end

    field :listening, Types::ListeningType, null: false, grants: "xixo:catalog:read",
          description: "What the person signed in played, beside what was added in the same days. Nobody else's plays " \
                       "are counted or shown." do
      argument :days, Integer, required: false, description: "7, the default, or 30."
    end

    def listening(days: nil)
      context[:grant].speaks_for.presence || raise(GraphQL::ExecutionError, "This token does not speak for a person.")
      Listening.new(context[:grant], days: days || 7)
    end

    field :up_next, [ Types::EpisodeType ], null: false, grants: "xixo:catalog:read",
          description: "What the person signed in can play next: what they put there, what they started, then new " \
                       "episodes of every show this xixo follows, newest first. #{Episode::UP_NEXT} at most."

    def up_next
      Episode.up_next(context[:grant].speaks_for).includes(feed: { references: :resource })
    end

    field :episode, Types::EpisodeType, grants: "xixo:catalog:read" do
      argument :id, ID, required: true
    end

    def episode(id:)
      Episode.find_by(id: id)
    end

    field :said_in_episodes, [ Types::EpisodeMomentType ], null: false, grants: "xixo:catalog:read",
          description: "Where these words were said in an episode that has a transcript. #{Episode::Moment::FOUND} at most, newest episodes first." do
      argument :term, String, required: true
      argument :podcast_id, ID, required: false, description: "Only in this show."
    end

    def said_in_episodes(term:, podcast_id: nil)
      Episode::Moment.saying(term, context[:grant], podcast_id: podcast_id)
    end

    field :found_podcasts, [ Types::FoundPodcastType ], null: false, grants: "xixo:catalog:write",
          description: "Shows in the Apple Podcasts directory that match a few words, #{Podcast::Directory::MOST} at most. " \
                       "xixo sends the words to Apple." do
      argument :term, String, required: true
    end

    def found_podcasts(term:)
      Podcast::Directory.find(term)
    rescue Podcast::Source::Unreadable, Download::Failed
      raise GraphQL::ExecutionError, "Podcast search did not answer. Try again in a minute."
    end

    field :top_podcasts, [ Types::FoundPodcastType ], null: false, grants: "xixo:catalog:write",
          description: "The most popular shows in the Apple Podcasts directory in one country, " \
                       "#{Podcast::Directory::MOST_TOP} at most. xixo sends Apple the country and the category, and " \
                       "keeps each list for six hours." do
      argument :country, String, required: true,
               description: "Two letters for the country, one of podcastCountries. Any other value lists the United States."
      argument :category, ID, required: false, description: "Only shows in this category, one of podcastCategories."
    end

    def top_podcasts(country:, category: nil)
      Podcast::Directory.top(country, category: category)
    rescue Podcast::Source::Unreadable, Download::Failed
      raise GraphQL::ExecutionError, "The Apple Podcasts directory did not answer. Try again later."
    end

    field :podcast_categories, [ Types::PodcastCategoryType ], null: false, grants: "xixo:catalog:read",
          description: "The categories topPodcasts can list, by name."

    def podcast_categories
      Podcast::Directory.categories
    end

    field :podcast_countries, [ String ], null: false, grants: "xixo:catalog:read",
          description: "The countries topPodcasts can list, as two lowercase letters."

    def podcast_countries
      Podcast::Directory::COUNTRIES
    end

    field :cast_links, [ Types::CastLinkType ], null: false, grants: "xixo:catalog:read",
          description: "Links a speaker or a TV can open without signing in. Each opens one song, one video, or one " \
                       "cover, and lasts six hours. xixo checks that the person who asked can still read the file " \
                       "every time the link is opened. A path that is not a song, a video, or a cover they can read " \
                       "is left out. The link to a video that xixo plays in parts opens a playlist of those parts." do
      argument :paths, [ String ], required: true,
               description: "The contentUrl of a song or a video, the thumbnailUrl of an item, or the artUrl of an album or a podcast. " \
                            "Up to #{CastLink::MOST}."
    end

    def cast_links(paths:)
      if paths.size > CastLink::MOST
        raise GraphQL::ExecutionError, "Ask for #{CastLink::MOST} links or fewer at a time."
      end

      CastLink.for(paths, context[:grant]).tap do |links|
        AuditEvent.record(
          channel: "graphql", action: "cast_links", status: "ok", grant: context[:grant], context: Current.audit,
          told: "made #{links.size} #{'link'.pluralize(links.size)} for a speaker",
          arguments: { "paths" => links.map(&:path) }
        )
      end
    end

    field :tracks, [ Types::TrackType ], null: false, grants: "xixo:catalog:read",
          description: "The tracks whose title, artist, or album holds every word of the query, by artist, then by album." do
      argument :query, String, required: true
      argument :limit, Integer, required: false, default_value: Track::FOUND
    end

    def tracks(query:, limit:)
      Track.heard_by(context[:grant]).named_like(query).by_artist
           .includes(feed: :references).limit(limit.to_i.clamp(1, Track::FOUND))
    end

    field :types, [ Types::TypeCountType ], null: false, grants: "xixo:catalog:read"

    def types
      readable.where(parent_id: nil).group(:type).order(count_all: :desc).count.map do |type, count|
        { type: type, count: count }
      end
    end

    field :resources, [ Types::ResourceType ], null: false, grants: "xixo:resources:read" do
      argument :archived, Boolean, required: false,
               description: "Left off, the ones still in use. True, the archived ones."
    end

    def resources(archived: false)
      scope = archived ? Resource.attended.reachable_by(context[:grant]).where.not(archived_at: nil) : Resource.visible_to(context[:grant])

      scope.includes(:via).order(:type, :key)
    end

    field :waiting_for_machines, [ Types::WaitingFilesType ], null: false, grants: "xixo:resources:read",
          description: "Files from no machine in particular, or from one that lends them, whose reading waits " \
                       "for a connected machine that reads for others and has their program, by kind."

    def waiting_for_machines = Types::WaitingFilesType.on(context, nil)

    field :discovered, [ Types::DiscoveredNodeType ], null: false, grants: "xixo:resources:read",
          extras: [ :lookahead ],
          description: "What a transport reaches, offered as resources to attach: the folders a machine running " \
                       "xixo link shares." do
      argument :via, String, required: true, description: "The key of the transport."
    end

    def discovered(via:, lookahead:)
      Resource.transport!(via, context[:grant]).discovered(services: lookahead.selects?(:services))
    rescue Resource::Refused, Resource::Failed => e
      raise GraphQL::ExecutionError, e.message
    end

    field :ask_machines, [ Types::AskMachineType ], null: false, grants: "xixo:resources:read",
          description: "The machines you linked that have Claude or ChatGPT installed, for asking with them from the " \
                       "Ask page. Nobody else sees yours."

    def ask_machines = Resource::Machine.asked_by(context[:grant])

    field :link_up, Types::LinkUpType, grants: "xixo:resources:read",
          description: "What the command that links up a machine needs. Empty for a token that speaks for no person."

    def link_up
      return nil unless context[:grant].administers? || context[:grant].speaks_for.present?

      { xixo: context[:origin] || context[:tenant].origin,
        systems: Resource::Machine::Downloads.builds.map(&:os).uniq & Resource::Machine::Script::SYSTEMS.keys }
    rescue Tenant::Unconfigured
      nil
    end

    field :link_requests, [ Types::LinkRequestType ], null: false, grants: "xixo:resources:read",
          description: "The machines asking to link up, and those approved in the last ten minutes. An " \
                       "administrator sees them all. Anyone else sees the ones they approved."

    def link_requests
      return LinkRequest.shown.includes(:resource) if context[:grant].administers?
      return [] if context[:grant].speaks_for.blank?

      LinkRequest.shown.where(decided_by: context[:grant].speaks_for).includes(:resource)
    end

    field :link_request, Types::LinkRequestType, grants: "xixo:resources:read",
          description: "The machine asking to link up with the code it shows. Empty for a token that speaks for no person." do
      argument :code, String, required: true
    end

    def link_request(code:)
      return nil unless context[:grant].administers? || context[:grant].speaks_for.present?

      LinkRequest.by_code(code)
    end

    field :resource_types, [ Types::AttachingType ], null: false, grants: "xixo:resources:read",
          description: "Every type that can be attached, and what each of them needs."

    def resource_types
      Resource.attachable.map do |klass|
        klass.attaching.merge(
          type: klass.sti_name,
          keyed: klass.attaching[:keyed] == true,
          capabilities: klass.capabilities.map(&:to_s),
          syncs: klass.method_defined?(:each_page),
          delegated: klass.delegated?,
          routable: klass.routable?,
          addressed_by: klass.addressed_by
        )
      end
    end

    field :run, Types::RunType, null: true, grants: "xixo:catalog:read" do
      argument :id, ID, required: true
    end

    def run(id:)
      Run.visible_to(context[:grant]).find_by(id: id)
    end

    field :runs, Types::RunPageType, null: false, grants: "xixo:catalog:read" do
      argument :kind, String, required: false
      argument :resource_id, ID, required: false, description: "Only the runs of this resource."
      argument :status, String, required: false
      argument :after, ID, required: false
      argument :limit, Integer, required: false
    end

    def runs(kind: nil, status: nil, resource_id: nil, after: nil, limit: nil)
      scope = Run.visible_to(context[:grant])
      scope = scope.where(kind: kind) if kind.present?
      scope = scope.where(resource_id: resource_id) if resource_id.present?
      scope = scope.where(status: status) if status.present?

      Page.of(scope, after: after, limit: limit)
    end

    field :analysis, Types::AnalysisType, null: true, grants: "xixo:catalog:read" do
      argument :id, ID, required: true
    end

    def analysis(id:)
      Analysis.readable_by(context[:grant]).find_by(id: id)
    end

    field :analyses, Types::AnalysisPageType, null: false, grants: "xixo:catalog:read" do
      argument :feed_id, ID, required: false
      argument :status, String, required: false
      argument :after, ID, required: false
      argument :limit, Integer, required: false
    end

    def analyses(feed_id: nil, status: nil, after: nil, limit: nil)
      scope = Analysis.readable_by(context[:grant])
      scope = scope.where(feed_id: feed_id) if feed_id.present?
      scope = scope.where(status: status) if status.present?

      Page.of(scope, after: after, limit: limit)
    end

    field :audit_events, Types::AuditEventPageType, null: false, grants: "xixo:catalog:read" do
      argument :status, String, required: false
      argument :actor, String, required: false
      argument :feed, ID, required: false
      argument :after, ID, required: false
      argument :limit, Integer, required: false
    end

    def audit_events(status: nil, actor: nil, feed: nil, after: nil, limit: nil)
      scope = AuditEvent.readable_by(context[:grant]).includes(:feed, analysis: :feed)
      scope = scope.where(status: status) if status.present?
      scope = scope.where(actor: actor) if actor.present?
      scope = scope.where(feed_id: feed).or(scope.where(analysis: Analysis.where(feed_id: feed))) if feed.present?

      Page.of(scope, after: after, limit: limit)
    end

    private

      def readable
        Feed.readable_by(context[:grant])
      end

      def listed(type, mime: nil, resource_id: nil, tag: nil, connected_to: nil, top_level: false)
        scope = readable.matching({ type: type, mime: mime, resource_id: resource_id, tag: tag }.compact)
        scope = scope.where(parent_id: nil) if top_level
        scope = scope.where(id: readable.find(connected_to).connected.select(:id)) if connected_to.present?
        scope
      end

      def slice_of(given)
        Feed::Slice.from(given, grant: context[:grant])
      rescue ArgumentError => e
        raise GraphQL::ExecutionError, e.message
      end

      def sliced(scope, given)
        slice_of(given).apply(scope)
      end
  end
end
