module Tool
  class Space < Base
    tool_name "space"
    scope "xixo:catalog:write"

    LOOKED = 40
    FOLDERS = 60
    GIST = 200

    description <<~TEXT
      The space this charter organizes: a folder a machine gave to xixo. do=look answers with the
      folders the space holds and how many files each holds, and, given folder, the key of another
      folder resource, the files there that have no proposal yet, newest first, up to 40, each with
      its id, path, content type, when it was added, and a gist. do=propose with id, into, and reason
      proposes moving that one file into the space, into a folder path inside it such as
      Finance/2026, keeping the file's name. A person approves the proposal before anything moves.
      Nothing here moves, renames, or deletes, and into never leaves the space.
    TEXT

    input_schema(
      properties: {
        do: { type: "string", enum: %w[look propose], description: "look or propose." },
        folder: { type: "string", description: "For look: the key of a folder resource to look through for files that belong in the space." },
        id: { type: "string", description: "For propose: the id of the file." },
        into: { type: "string", description: "For propose: the folder inside the space the file belongs in, such as Finance/2026. Empty puts it at the top." },
        reason: { type: "string", description: "For propose: why it belongs there, in one sentence." }
      },
      required: [ "do" ]
    )

    def self.call(server_context:, folder: nil, id: nil, into: nil, reason: nil, **held)
      verb = (held[:do] || held["do"]).to_s

      respond(server_context, { do: verb, folder: folder, id: id, into: into, reason: reason }.compact) do
        space = charter_space!

        case verb
        when "look" then looked(space, folder)
        when "propose" then proposed(space, id, into, reason)
        else raise ArgumentError, "no such action '#{verb}'"
        end
      end
    end

    def self.saying(arguments)
      arguments[:do].to_s == "propose" ? "proposed moving #{named(arguments[:id])} into #{arguments[:into].presence || 'the top of the space'}" : "looked at #{arguments[:folder].presence || 'the space'}"
    end

    def self.charter_space!
      charter = Feed.find_by(id: Current.acting_for)
      space = charter&.space
      raise ArgumentError, "only a charter run uses space" if charter.nil? || !charter.charter? || space.nil?

      space
    end

    def self.looked(space, folder)
      held = { space: space.key, machine: space.machine&.key, folders: shelves(space) }
      return held if folder.blank?

      source = ::Resource::Filesystem.visible_to(Current.grant).find_by(key: folder.to_s) ||
               raise(ArgumentError, "no folder resource called #{folder}")
      raise ArgumentError, "#{folder} is the space itself" if source.id == space.id

      held.merge(folder: source.key, files: candidates(space, source))
    end

    def self.shelves(space)
      Reference.originals.where(resource_id: space.id, gone_at: nil).pluck(:locator_key)
               .group_by { |path| path.include?("/") ? path.rpartition("/").first : "" }
               .sort.first(FOLDERS).map { |path, files| { path: path, files: files.size } }
    end

    def self.candidates(space, source)
      proposed = Proposal.open.where(space: space).select(:feed_id)
      refs = Reference.originals.where(resource_id: source.id, gone_at: nil).where.not(feed_id: proposed)
      feeds = Feed.readable_by(Current.grant).where(id: refs.select(:feed_id), type: Feed::FILE)
                  .order(created_at: :desc).limit(LOOKED).to_a
      paths = refs.where(feed_id: feeds.map(&:id)).pluck(:feed_id, :locator_key).to_h

      feeds.map do |feed|
        { id: feed.id.to_s, path: paths[feed.id], mime: feed.mime, added: feed.created_at.utc.iso8601,
          gist: (feed.summary.presence || feed.title.presence || feed.key).to_s.squish.truncate(GIST) }.compact
      end
    end

    def self.proposed(space, id, into, reason)
      feed = Feed.readable_by(Current.grant).find_by(id: id, type: Feed::FILE) || raise(ArgumentError, "no file with id #{id}")
      raise ArgumentError, "reason says why in a sentence" if reason.blank?

      held = Proposal.propose!(space: space, feed: feed, into: ::Move.folder_inside!(into, "into"), reason: reason,
                               analysis: Current.analysis)

      { proposal: held.id.to_s, file: feed.id.to_s, into: held.into, status: held.status }
    end
  end
end
