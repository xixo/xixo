class Resource
  class Repository < Resource
    include Tree

    NAME = /\A[a-z0-9](?:[a-z0-9-]|\.(?!\.)){0,62}\z/
    BRANCHES = "refs/heads/".freeze
    FIRST_BRANCH = "main".freeze
    PREFERRED = %w[main master trunk].freeze
    MAX_PUSH = 1.gigabyte
    HIDDEN = "refs/xixo".freeze
    RUN_WITHIN = 2.minutes
    SERVED_WITHIN = 30.minutes

    def self.attaching
      {
        label: "A git repository xixo hosts",
        blurb: "Push to it and clone from it with git, using your sign-in to xixo. Every file at the tip " \
               "of its default branch is an item.",
        names: "A name for the repository",
        fields: []
      }
    end

    def self.routable?
      true
    end

    def self.root
      ENV["XIXO_REPOSITORY_ROOT"].presence || Rails.root.join("storage/repositories").to_s
    end

    def self.configured
      {
        "core.hooksPath" => File::NULL,
        "receive.fsckObjects" => "true",
        "receive.maxInputSize" => MAX_PUSH.to_s,
        "transfer.hideRefs" => HIDDEN,
        "http.uploadpack" => "true",
        "http.receivepack" => "true",
        "gc.autoDetach" => "false",
        "init.defaultBranch" => FIRST_BRANCH
      }
    end

    def self.environment
      held = configured.each_with_index.each_with_object({}) do |((name, value), index), env|
        env["GIT_CONFIG_KEY_#{index}"] = name
        env["GIT_CONFIG_VALUE_#{index}"] = value
      end

      held.merge(
        "PATH" => ENV.fetch("PATH", "/usr/local/bin:/usr/bin:/bin"),
        "HOME" => File::NULL,
        "GIT_CONFIG_COUNT" => configured.size.to_s,
        "GIT_CONFIG_GLOBAL" => File::NULL,
        "GIT_CONFIG_SYSTEM" => File::NULL,
        "GIT_TERMINAL_PROMPT" => "0",
        "LC_ALL" => "C"
      )
    end

    validate :its_name_is_an_address
    validate :it_lives_where_git_runs

    def on_machine?
      via.is_a?(Resource::Machine)
    end

    def served_on_machine(path:, method:, service:, content_type:, encoding:, protocol:, user:, input:)
      asked = {
        "do" => "serve", "path" => path, "method" => method, "service" => service.to_s,
        "content_type" => content_type.to_s, "encoding" => encoding.to_s, "protocol" => protocol.to_s, "user" => user.to_s
      }

      via.git(self, asked, input: input, within: SERVED_WITHIN)
    end

    def working_dir
      File.join(self.class.root, Integer(tenant_id).to_s, "#{Integer(id)}.git")
    end

    def clone_url(origin = Current.origin)
      return if origin.blank?

      "#{origin.to_s.chomp('/')}/git/#{key}.git"
    end

    def tree_said
      { "clone_url" => clone_url, "ref" => ref }
    end

    def ref
      branch || FIRST_BRANCH
    end

    def branch
      said = git("symbolic-ref", "--quiet", "--short", "HEAD").strip
      said.presence
    rescue Resource::Failed
      nil
    end

    def check!
      if on_machine?
        via.git(self, { "do" => "init" }, within: RUN_WITHIN).close!
      else
        prepare!
        git("rev-parse", "--git-dir")
      end

      true
    end

    def each_page(cursor: nil, prefix: nil, walk: nil, &)
      prepare!
      settle_head!
      return if tip.nil?

      super
    end

    def tip
      git("rev-parse", "--verify", "--quiet", "HEAD^{commit}").strip.presence
    rescue Resource::Failed
      nil
    end

    def prepare!
      return if on_machine?
      return if File.directory?(File.join(working_dir, "objects"))

      FileUtils.mkdir_p(File.dirname(working_dir), mode: 0o700)
      run("git", "init", "--bare", "--quiet", "--initial-branch=#{FIRST_BRANCH}", working_dir)
    end

    def held_refs
      git("for-each-ref", "--format=%(objectname) %(refname)").lines.reject { |line| line.include?(" #{HIDDEN}/") }
    end

    def pushed!(grant: nil, context: {})
      settle_head!

      AuditEvent.record(
        channel: "git", action: "push", status: "ok", grant: grant, context: context,
        told: "pushed to #{key}", arguments: { "repository" => key, "tip" => tip }.compact
      )

      catalog_soon
    end

    def catalog_soon
      return if archived_at.present?

      sync! || CatalogRepositoryJob.set(wait: 1.minute).perform_later(id)
    end

    def delete!
      held = on_machine? ? via : working_dir
      places = super

      held.is_a?(Resource::Machine) ? removed_from(held) : FileUtils.rm_rf(held)
      places
    end

    private

      def pull!
        prepare!
        settle_head!

        head = tip || raise(Resource::Failed, "#{key}: nothing has been pushed yet")
        git("update-ref", HEAD, head)
        true
      end

      def settle_head!
        return if tip.present?

        held = git("for-each-ref", "--format=%(refname)", BRANCHES).lines.map(&:strip).compact_blank
        return if held.empty?

        chosen = PREFERRED.map { |name| "#{BRANCHES}#{name}" }.find { |name| held.include?(name) } || held.min
        git("symbolic-ref", "HEAD", chosen)
      end

      def git(*args, binary: false)
        return run("git", "-C", working_dir, *args, binary: binary) unless on_machine?

        file = via.git(self, { "do" => "run", "args" => args.map(&:to_s) }, within: RUN_WITHIN)
        said = file.read
        binary ? said.b : said.force_encoding(Encoding::UTF_8)
      ensure
        file&.close!
      end

      def removed_from(machine)
        machine.git(self, { "do" => "delete" }, within: RUN_WITHIN).close!
      rescue Resource::Failed => e
        Rails.logger.warn("#{key}: #{machine.key} did not remove the repository: #{e.message}")
      end

      def it_lives_where_git_runs
        if persisted? && will_save_change_to_via_id?
          errors.add(:via, "stays on the machine the repository was made on")
        elsif via.present? && !(on_machine? && via.hosts_git?)
          errors.add(:via, "is a machine whose xixo link runs git, or nothing for the server xixo runs on")
        end
      end

      def run(*command, binary: false)
        stdout, stderr, status = Command.capture(*command, env: self.class.environment, clean: true, binary: binary)

        return stdout if status.success?

        raise Resource::Failed, "#{key}: git #{(command - [ "-C", working_dir ]).second} failed: #{stderr.to_s.squish.truncate(300)}"
      rescue Errno::ENOENT
        raise Resource::Unusable, "#{key}: git is not installed where xixo runs"
      rescue Command::Stopped => e
        raise Resource::Failed, "#{key}: #{e.message}"
      end

      def its_name_is_an_address
        return if key.to_s.match?(NAME) && !key.to_s.end_with?(".git", ".")

        errors.add(:key, "names the repository's address, so it is lowercase letters, digits, dots, and " \
                         "dashes, starts with a letter or a digit, and does not end in .git")
      end
  end
end
