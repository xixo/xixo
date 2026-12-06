module MachineGit
  ASKED = %w[repository do args method path service content_type encoding protocol user upload size].freeze

  class << self
    attr_accessor :root, :asked
  end

  def git(repository_id, args, input: nil, **options)
    return super if MachineGit.root.nil?

    held = args.merge(input.nil? ? {} : { "upload" => "u", "size" => input.size }).merge("repository" => repository_id.to_s)
    raise ArgumentError, "xixo link would refuse #{held.keys - ASKED}" unless (held.keys - ASKED).empty?
    raise Resource::Offline, "#{key}: xixo link is not connected" unless connected?

    MachineGit.asked << held
    dir = File.join(MachineGit.root, "#{repository_id}.git")
    env = Resource::Repository.environment
    Open3.capture3(env, "git", "init", "--bare", "--quiet", "--initial-branch=main", dir) unless File.directory?(File.join(dir, "objects"))

    case held["do"]
    when "run" then git_ran(env.merge("GIT_DIR" => dir), held["args"])
    when "serve" then git_served(env, held, input)
    when "init" then git_file("")
    when "delete" then FileUtils.rm_rf(dir) && git_file("")
    end
  end

  private

    def git_ran(env, args)
      out, err, status = Open3.capture3(env, "git", *args, binmode: true)
      raise Resource::Machine::Refusal, "#{key}: xixo link said git failed: #{err.squish}" unless status.success?

      git_file(out)
    end

    def git_served(env, held, input)
      cgi = env.merge(
        "GIT_PROJECT_ROOT" => MachineGit.root, "GIT_HTTP_EXPORT_ALL" => "1",
        "PATH_INFO" => "/#{held['repository']}.git/#{held['path']}", "REQUEST_METHOD" => held["method"],
        "QUERY_STRING" => held["path"] == "info/refs" ? "service=#{held['service']}" : "",
        "CONTENT_TYPE" => held["content_type"], "REMOTE_USER" => held["user"], "GIT_PROTOCOL" => held["protocol"],
        "HTTP_CONTENT_ENCODING" => held["encoding"], "CONTENT_LENGTH" => input&.size.to_s
      ).compact_blank
      out, err, status = Open3.capture3(cgi, "git", "http-backend", stdin_data: input&.read.to_s, binmode: true)
      raise Resource::Machine::Refusal, "#{key}: xixo link said git failed: #{err.squish}" unless status.success?

      git_file(out)
    end

    def git_file(out)
      Tempfile.new("machine-git", binmode: true).tap do |held|
        held.write(out)
        held.rewind
      end
    end
end

Resource::Machine.prepend(MachineGit)
