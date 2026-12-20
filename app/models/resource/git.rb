require "open3"

class Resource
  class Git < Resource
    include Tree

    DEFAULT_PROTOCOLS = "https".freeze
    TIMEOUT = 300

    def self.routable?
      true
    end

    def self.attaching
      {
        label: "A git repository",
        blurb: "The files in a repository hosted somewhere else, such as GitHub or GitLab.",
        names: "A name for it",
        fields: [
          field("url", "The repository's address", required: true,
                help: "The HTTPS address you clone it from.",
                placeholder: "https://github.com/acme/widgets.git"),
          field("ref", "Branch", help: "The default branch unless you name another.",
                placeholder: "main"),
          field("token", "An access token", secret: true, asked: true,
                help: "Only a private repository needs one. Skip this for a public one. It travels through an askpass helper, " \
                      "never in the URL or the command line.")
        ]
      }
    end

    def self.root
      ENV["XIXO_GIT_ROOT"].presence
    end

    def self.protocols
      ENV.fetch("XIXO_GIT_PROTOCOLS", DEFAULT_PROTOCOLS).split(",").map(&:strip).compact_blank
    end

    validate :it_names_a_repository

    def url
      details.fetch("url", "").to_s.strip
    end

    def ref
      details["ref"].presence || "HEAD"
    end

    def working_dir
      root = self.class.root

      if root.blank?
        raise Resource::Unusable,
              "#{key}: no clone root is set — a server holding more than one tenant's catalogue " \
              "does not write clones wherever it likes. Set XIXO_GIT_ROOT."
      end

      File.join(root, tenant_id.to_s, "#{Integer(id)}.git")
    end

    def check!
      pinned = permitted!

      refs = with_askpass do |env|
        git(*resolving(pinned), "ls-remote", "--heads", url, env: env, bare: true)
      end

      raise Resource::Failed, "#{key}: #{url} served no branches" if refs.strip.empty?

      true
    end

    def tree_said
      { "url" => url, "ref" => ref }
    end

    private

      def pull!
        pinned = permitted!
        prepare!

        with_askpass do |env|
          git(*resolving(pinned), "fetch", "--depth", "1", "--no-tags", url, "+#{ref}:#{HEAD}", env: env)
        end

        true
      end

      def prepare!
        return if File.directory?(File.join(working_dir, "objects"))

        FileUtils.mkdir_p(working_dir)
        git("init", "--bare", "--quiet", working_dir, bare: true)
      end

      # The token reaches git through a helper it executes rather than through the URL or the
      # command line, both of which any other process on the box can read.
      def with_askpass
        token = credentials["token"].presence

        return yield({}) if token.nil?

        Tempfile.create([ "askpass", ".sh" ]) do |file|
          file.write("#!/bin/sh\nprintf '%s' \"$XIXO_GIT_TOKEN\"\n")
          file.close
          File.chmod(0o700, file.path)

          yield({ "GIT_ASKPASS" => file.path, "XIXO_GIT_TOKEN" => token })
        end
      end

      def permitted!
        uri = URI.parse(url)

        if uri.userinfo.present?
          raise Resource::Unusable,
                "#{key}: a url carrying a name or token would show it to anyone who can list " \
                "this resource — put the token in its own field"
        end

        unless self.class.protocols.include?(uri.scheme)
          raise Resource::Unusable,
                "#{key}: #{uri.scheme.presence || 'that'} is not one of XIXO_GIT_PROTOCOLS " \
                "(#{self.class.protocols.join(', ')})"
        end

        unless uri.is_a?(URI::HTTP)
          return nil if via.nil?

          raise Resource::Unusable, "#{key}: only an http or https url is reached through #{via.key}"
        end

        PublicAddress.pinned!(url, through: through)
      rescue URI::InvalidURIError
        raise Resource::Unusable, "#{key}: #{url} is not a url"
      rescue PublicAddress::Blocked => e
        raise Resource::Unusable, "#{key}: #{e.message}"
      rescue PublicAddress::Unresolvable => e
        raise Resource::Failed, "#{key}: #{e.message}"
      end

      def git(*args, env: {}, binary: false, bare: false)
        command = [ "git" ]
        command += [ "-C", working_dir ] unless bare
        command += %w[-c protocol.file.allow=never -c core.askPass= -c credential.helper=
                      -c http.followRedirects=false]
        command += args.map(&:to_s)

        run(environment(env), command, binary: binary)
      end

      def environment(extra)
        {
          "GIT_TERMINAL_PROMPT" => "0",
          "GIT_ALLOW_PROTOCOL" => self.class.protocols.join(":"),
          "GIT_CONFIG_GLOBAL" => File::NULL,
          "GIT_CONFIG_SYSTEM" => File::NULL,
          "GIT_ASKPASS" => "",
          "LC_ALL" => "C"
        }.merge(extra)
      end

      def resolving(pinned)
        return [] if pinned.nil?

        address = pinned.address.include?(":") ? "[#{pinned.address}]" : pinned.address

        [ "-c", "http.curloptResolve=#{pinned.uri.hostname}:#{pinned.uri.port}:#{address}" ]
      end

      def run(env, command, binary:)
        stdout, stderr, status = capture(env, command, binary)

        return stdout if status.success?

        raise Resource::Failed, "#{key}: git #{command[-2]} — #{scrubbed(stderr)}"
      rescue Errno::ENOENT
        raise Resource::Unusable, "#{key}: git is not installed where the worker runs"
      end

      def capture(env, command, binary)
        Command.capture(*command, env: env, seconds: TIMEOUT, binary: binary)
      rescue Command::Stopped
        raise Resource::Failed, "#{key}: git #{command[-2]} ran past #{TIMEOUT}s and was stopped"
      end

      def scrubbed(said)
        held = said.to_s.squish.truncate(300)
        token = credentials["token"].presence

        token ? held.gsub(token, "…") : held
      end

      def it_names_a_repository
        return errors.add(:details, "must name a url") if url.blank?

        permitted!
      rescue Resource::Failed => e
        errors.add(:details, e.message.split(": ", 2).last)
      end
  end
end
