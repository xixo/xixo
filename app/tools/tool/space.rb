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
      Finance/2026, keeping the file's name. A person approves the proposal before anything moves,
      unless the space is set to organize, in which case the move starts at once until the run's cap
      on moves or bytes is reached, and the answer says which. Nothing here renames or deletes, and
      into never leaves the space.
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

    def self.charter!
      charter = Feed.find_by(id: Current.acting_for)
      raise ArgumentError, "only a charter run uses space" if charter.nil? || !charter.charter? || charter.space.nil?

      charter
    end

    def self.charter_space!
      charter!.space
    end

    def self.looked(space, folder)
      held = { space: space.key, machine: space.machine&.key, folders: shelves(space) }
      return held if folder.blank?

      source = ::Resource::Filesystem.visible_to(Current.grant).find_by(key: folder.to_s) ||
               raise(ArgumentError, "no folder resource called #{folder}")
      raise ArgumentError, "#{folder} is the space itself" if source.id == space.id

      charter!.schedule&.learned!(source.id)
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
      told = { proposal: held.id.to_s, file: feed.id.to_s, into: held.into, status: held.status }
      schedule = charter!.schedule
      return told.merge(note: "a person approves it before it moves") unless schedule&.organizes?

      organized(held, schedule, told)
    end

    def self.organized(held, schedule, told)
      moved = Proposal.moved_by(Current.analysis)
      if moved.count >= schedule.moves_allowed
        return told.merge(note: "this run has moved its #{schedule.moves_allowed} files, the space's cap, so this one " \
                                "and any more wait for a person. Stop proposing.")
      end

      if moved.sum(:size) + held.size.to_i > schedule.bytes_allowed
        return told.merge(note: "this run has moved its #{schedule.bytes_allowed} bytes, the space's cap, so this " \
                                "one and any more wait for a person. Stop proposing.")
      end

      held.approve!(Current.grant, by: Proposal::CHARTER)
      told.merge(status: held.status, run: held.run_id.to_s, note: "the space organizes, so the move started")
    rescue Resource::Refused, ArgumentError => e
      told.merge(note: "it waits for a person, since the move could not start: #{e.message}")
    end
  end
end
