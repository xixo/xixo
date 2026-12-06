class Resource
  module Tree
    extend ActiveSupport::Concern

    HEAD = "refs/xixo/head".freeze
    CHECKPOINT = "refs/xixo/checkpoint".freeze
    NAMED = 200
    PAGE = 500
    MAX_BLOB = 2.megabytes
    ENTRY = /\A(\d+) (\w+) ([0-9a-f]+)\s+(\d+|-)\t(.+)\z/

    Entry = Data.define(:path, :sha, :size)

    class_methods do
      def command_schema
        {
          list: { prefix: "string?", limit: "integer?" },
          get: { path: "string" },
          keep: { path: "string" }
        }
      end

      def walks_changes?
        true
      end
    end

    def each_page(cursor: nil, prefix: nil, walk: nil)
      since = walk&.since.to_h["commit"]
      prepare!
      kept = since.present? && holds?(since)
      git("update-ref", CHECKPOINT, since) if kept
      pull!
      walk&.reached({ "commit" => git("rev-parse", HEAD).strip }, first: true)

      found = if kept
        changed_since(since, prefix, walk)
      else
        walk&.start_over! if since.present?
        entries(prefix, walk)
      end

      resumed = cursor.present? && found.index { |entry| entry.path == cursor }
      found = found.drop(resumed + 1) if resumed

      found.each_slice(PAGE) { |batch| yield batch, batch.last.path }
    end

    def object_for(path)
      pull!

      entries(path).find { |held| held.path == path } ||
        raise(Resource::Failed, "#{key}: no #{path} at #{ref}")
    end

    def locator_for(entry)
      { "path" => entry.path, "sha" => entry.sha, "size" => entry.size }
    end

    def locator_key_for(entry)
      entry.is_a?(Entry) ? entry.path : entry.to_s
    end

    def version_for(locator)
      locator.to_h["sha"].presence
    end

    def download(locator)
      sha = locator.fetch("sha")

      StringIO.new(git("cat-file", "blob", sha, binary: true))
    end

    def command_list(prefix: nil, limit: nil)
      pull!

      count = (limit || 100).to_i.clamp(1, PAGE)

      tree_said.merge("files" => entries(prefix).first(count).map { |entry| locator_for(entry) })
    end

    def command_keep(path:) = kept(path)

    def command_get(path:)
      entry = object_for(path)

      locator_for(entry).merge("text" => download(locator_for(entry)).read.force_encoding("UTF-8").scrub)
    end

    private

      def entries(prefix, walk = nil)
        under = prefix.to_s.delete_prefix("/").chomp("/")
        wanted = under.present? ? [ "--", under ] : []
        listed = git("ls-tree", "-r", "-l", HEAD, *wanted)

        listed.lines.filter_map { |line| small(parsed(line), walk) }
      end

      def small(entry, walk)
        return nil if entry.nil?
        return entry if entry.size <= MAX_BLOB

        walk&.skipped(entry.path, "#{entry.size.to_fs(:human_size)}, over the " \
                                  "#{MAX_BLOB.to_fs(:human_size)} limit for a file")
        nil
      end

      def changed_since(since, prefix, walk)
        under = prefix.to_s.delete_prefix("/").chomp("/")
        said = git("diff", "--name-status", "--no-renames", "-z", since, HEAD, "--", *under.presence)
        changed = said.split("\0").each_slice(2).group_by(&:first).transform_values { |pairs| pairs.map(&:last) }

        walk.gone(changed.fetch("D", []))

        named = changed.except("D").values.flatten.sort
        named.each_slice(NAMED).flat_map { |paths| entries_named(paths, walk) }.sort_by(&:path)
      end

      def entries_named(paths, walk)
        git("ls-tree", "-l", HEAD, "--", *paths).lines.filter_map { |line| small(parsed(line), walk) }
      end

      def holds?(sha)
        return false unless sha.to_s.match?(/\A\h{40,64}\z/)

        git("cat-file", "-e", "#{sha}^{commit}")
        true
      rescue Resource::Failed
        false
      end

      def parsed(line)
        matched = ENTRY.match(line.chomp)

        return nil if matched.nil? || matched[2] != "blob"

        Entry.new(path: matched[5], sha: matched[3], size: matched[4].to_i)
      end
  end
end
