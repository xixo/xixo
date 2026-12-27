require "puma"
require "puma/log_writer"
require "puma/events"

module GitServer
  SETTLES_WITHIN = 30

  class Counted
    def initialize(app)
      @app = app
    end

    def call(env)
      GitServer.entered
      status, headers, body = @app.call(env)

      [ status, headers, Rack::BodyProxy.new(body) { GitServer.left } ]
    rescue Exception
      GitServer.left
      raise
    end
  end

  @serving = 0
  @lock = Mutex.new
  @idle = ConditionVariable.new

  def self.entered
    @lock.synchronize { @serving += 1 }
  end

  def self.left
    @lock.synchronize do
      @serving -= 1
      @idle.broadcast if @serving.zero?
    end
  end

  def self.settle
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + SETTLES_WITHIN

    @lock.synchronize do
      while @serving.positive?
        left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise "the test git server was still answering after #{SETTLES_WITHIN} seconds" unless left.positive?

        @idle.wait(@lock, left)
      end
    end
  end

  def self.port
    @port ||= begin
      server = Puma::Server.new(Counted.new(Rails.application), Puma::Events.new,
                                min_threads: 1, max_threads: 4, log_writer: Puma::LogWriter.null)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      server.connected_ports.first
    end
  end

  def git_host(tenant)
    "#{tenant.subdomain}.xixo.test"
  end

  def clone_url(tenant, name)
    "http://#{git_host(tenant)}:#{GitServer.port}/git/#{name}.git"
  end

  def git_token(tenant, scopes:, subject: "test")
    issuer.mint(subdomain: tenant.subdomain, subject: subject, scopes: scopes,
                audience: "http://#{git_host(tenant)}:#{GitServer.port}/mcp")
  end

  def git(*args, tenant:, token: nil, dir: nil)
    command = [ "git" ]
    command += [ "-C", dir ] if dir
    command += [ "-c", "http.curloptResolve=#{git_host(tenant)}:#{GitServer.port}:127.0.0.1" ]
    command += [ "-c", "credential.helper=", "-c", "core.askPass=" ]
    command += [ "-c", "http.extraHeader=Authorization: Basic #{Base64.strict_encode64("xixo:#{token}")}" ] if token
    command += args

    env = { "GIT_TERMINAL_PROMPT" => "0", "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_SYSTEM" => File::NULL,
            "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.test",
            "GIT_COMMITTER_NAME" => "Test", "GIT_COMMITTER_EMAIL" => "test@example.test" }

    Open3.capture3(env, *command).tap { GitServer.settle }
  end

  def git!(*args, **options)
    out, err, status = git(*args, **options)
    assert status.success?, "git #{args.first} failed: #{err}"
    out
  end

  def work_tree(files)
    dir = Dir.mktmpdir("xixo-git-work")
    @work_trees = (@work_trees || []) << dir

    Open3.capture3("git", "init", "--quiet", "--initial-branch=main", dir)
    files.each do |path, body|
      FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
      File.write(File.join(dir, path), body)
    end
    Open3.capture3({ "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.test",
                     "GIT_COMMITTER_NAME" => "Test", "GIT_COMMITTER_EMAIL" => "test@example.test" },
                   "sh", "-c", "git -C '#{dir}' add -A && git -C '#{dir}' commit --quiet -m first")
    dir
  end

  def forget_work_trees
    Array(@work_trees).each { |dir| FileUtils.remove_entry(dir, true) }
  end
end
