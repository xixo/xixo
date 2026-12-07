module Tool
  class Space < Base
    tool_name "space"
    scope "xixo:catalog:write"

    LOOKED = 40
    FOLDERS = 60
    GIST = 200

    description <<~TEXT
      The folder this organizer organizes. do=look answers with the folders it holds and how many
      files each holds, its layout, the keys of the folders it brings files in from, and, given folder, the key of a folder resource, the files there
      that have no proposal yet, newest first, up to 40, each with its id, path, content type, when it
      was added, and a gist. folder can be the organized folder itself, to rearrange what it holds, or
      another folder, to bring files in. A file whose exact bytes the organized folder already holds
      says so in twin, with the path there. do=propose with id, into, reason, and sure proposes moving
      that one file to a folder path inside the organized folder, such as Finance, keeping the file's
      name. A file from a read-only folder is copied, and its original stays where it is. A file that
      already has a copy in the organized folder is left out of look. When the folder has a layout, the file's own date is added under into, so name the folder
      only. sure true starts the move at once, until the run's cap on moves or bytes is reached, and
      the answer says which. sure false leaves it for a person to approve. Proposing a twin proposes
      removing the other copy, which a person always approves. Nothing here renames, and into never
      leaves the organized folder.
    TEXT

    input_schema(
      properties: {
        do: { type: "string", enum: %w[look propose], description: "look or propose." },
        folder: { type: "string", description: "For look: the key of a folder resource to look through for files that belong in the space." },
        id: { type: "string", description: "For propose: the id of the file." },
        into: { type: "string", description: "For propose: the folder inside the space the file belongs in, such as Finance. Empty puts it at the top. The layout adds the date." },
        reason: { type: "string", description: "For propose: why it belongs there, in one sentence." },
        sure: { type: "boolean", description: "For propose: true when the prompt plainly asks for this move, so it starts at once. False leaves it for a person." }
      },
      required: [ "do" ]
    )

    def self.call(server_context:, folder: nil, id: nil, into: nil, reason: nil, sure: nil, **held)
      verb = (held[:do] || held["do"]).to_s

      respond(server_context, { do: verb, folder: folder, id: id, into: into, reason: reason, sure: sure }.compact) do
        space = charter_space!

        case verb
        when "look" then looked(space, folder)
        when "propose" then proposed(space, id, into, reason, sure == true || sure.to_s == "true")
        else raise ArgumentError, "no such action '#{verb}'"
        end
      end
    end

    def self.saying(arguments)
      arguments[:do].to_s == "propose" ? "proposed #{named(arguments[:id])} for #{arguments[:into].presence || 'the top of the space'}" : "looked at #{arguments[:folder].presence || 'the space'}"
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
      held = { space: space.key, machine: space.machine&.key, layout: layout_told(space), draws_from: drawn(space).presence,
               folders: shelves(space) }.compact
      return held if folder.blank?

      source = ::Resource::Filesystem.visible_to(Current.grant).find_by(key: folder.to_s) ||
               raise(ArgumentError, "no folder resource called #{folder}")
      charter!.schedule&.learned!(source.id) unless source.id == space.id
      copied = Proposal.copied_from?(space, source)
      held.merge(folder: source.key, files: candidates(space, source, copied),
                 copies: ("#{source.key} is read only, so its files are copied and the originals stay" if copied)).compact
    end

    def self.drawn(space)
      ids = charter!.schedule&.source_ids.to_a
      ::Resource::Filesystem.visible_to(Current.grant).where(id: ids).where.not(id: space.id).pluck(:key)
    end

    def self.layout_told(space)
      schedule = space.charter&.schedule
      return nil unless schedule&.laid_out?

      "the space is laid out #{schedule.layout_said}: the file's own date is added under into, so name the folder only"
    end

    def self.shelves(space)
      Reference.originals.where(resource_id: space.id, gone_at: nil).pluck(:locator_key)
               .group_by { |path| path.include?("/") ? path.rpartition("/").first : "" }
               .sort.first(FOLDERS).map { |path, files| { path: path, files: files.size } }
    end

    def self.candidates(space, source, copied = false)
      proposed = Proposal.open.where(space: space).select(:feed_id)
      refs = Reference.originals.where(resource_id: source.id, gone_at: nil).where.not(feed_id: proposed)
      refs = uncopied(space, refs) if copied
      feeds = Feed.readable_by(Current.grant).where(id: refs.select(:feed_id), type: Feed::FILE)
                  .order(created_at: :desc).limit(LOOKED).to_a
      paths = refs.where(feed_id: feeds.map(&:id)).pluck(:feed_id, :locator_key).to_h
      twins = twins_of(space, refs.where(feed_id: feeds.map(&:id)))

      feeds.map do |feed|
        { id: feed.id.to_s, path: paths[feed.id], mime: feed.mime, added: feed.created_at.utc.iso8601, twin: twins[feed.id],
          gist: (feed.summary.presence || feed.title.presence || feed.key).to_s.squish.truncate(GIST) }.compact
      end
    end

    def self.uncopied(space, refs)
      kept = Reference.originals.where(resource_id: space.id, gone_at: nil)
      refs.where.not(feed_id: kept.select(:feed_id))
          .where("feed_references.digest IS NULL OR feed_references.digest NOT IN (?)", kept.where.not(digest: nil).select(:digest))
    end

    def self.twins_of(space, refs)
      held = refs.where.not(digest: [ nil, Fingerprint::EMPTY ]).pluck(:feed_id, :digest, :id)
      return {} if held.empty?

      kept = Reference.originals.where(resource_id: space.id, gone_at: nil, digest: held.map(&:second).uniq).order(:id)
                      .pluck(:digest, :locator_key, :id).group_by(&:first)
      held.to_h { |feed_id, digest, id| [ feed_id, kept[digest].to_a.find { |row| row.last != id }&.second ] }.compact
    end

    def self.proposed(space, id, into, reason, sure)
      feed = Feed.readable_by(Current.grant).find_by(id: id, type: Feed::FILE) || raise(ArgumentError, "no file with id #{id}")
      raise ArgumentError, "reason says why in a sentence" if reason.blank?

      held = Proposal.propose!(space: space, feed: feed, into: ::Move.folder_inside!(into, "into"), reason: reason,
                               analysis: Current.analysis, sure: sure)
      told = { proposal: held.id.to_s, file: feed.id.to_s, into: held.into, status: held.status }
      if held.twin?
        return told.merge(kind: held.kind, twin: held.twin_path,
                          note: "the space already holds these bytes at #{held.twin_path}, so this proposes removing the copy " \
                                "at #{held.from_path}, which a person approves")
      end

      schedule = charter!.schedule
      told = told.merge(kind: held.kind, note: "#{held.from_resource&.key} is read only, so the file is copied") if held.copy?
      return told.merge(note: [ told[:note], "a person approves it before it moves" ].compact.join(". ")) unless held.sure && schedule

      organized(held, schedule, told)
    end

    def self.organized(held, schedule, told)
      moved = Proposal.moved_by(Current.analysis)
      if moved.count >= schedule.moves_allowed
        return told.merge(note: "this run has moved its #{schedule.moves_allowed} files, the organizer's cap, so this one " \
                                "and any more wait for a person. Stop proposing.")
      end

      if moved.sum(:size) + held.size.to_i > schedule.bytes_allowed
        return told.merge(note: "this run has moved its #{schedule.bytes_allowed} bytes, the organizer's cap, so this " \
                                "one and any more wait for a person. Stop proposing.")
      end

      held.approve!(Current.grant, by: Proposal::CHARTER)
      told.merge(status: held.status, run: held.run_id.to_s, note: "it was sure, so the #{held.copy? ? 'copy' : 'move'} started")
    rescue Resource::Refused, ArgumentError => e
      told.merge(note: "it waits for a person, since the move could not start: #{e.message}")
    end
  end
end
