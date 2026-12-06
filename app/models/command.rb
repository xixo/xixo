module Command
  class Stopped < StandardError; end

  SECONDS = 600
  MEMORY = 4.gigabytes

  def self.capture(*args, env: {}, seconds: SECONDS, memory: MEMORY, binary: false, clean: false)
    Open3.popen3(env, *args, pgroup: true, rlimit_data: memory, unsetenv_others: clean) do |stdin, stdout, stderr, waiter|
      stdin.close
      stdout.binmode if binary
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }

      unless waiter.join(seconds)
        stop(waiter.pid)
        [ out, err ].each(&:kill)
        raise Stopped, "#{File.basename(args.first.to_s)} ran past #{seconds} seconds and was stopped"
      end

      [ out.value, err.value, waiter.value ]
    end
  end

  def self.between(*args, input:, output:, error:, env: {}, seconds: SECONDS, memory: MEMORY)
    pid = Process.spawn(env, *args, in: input, out: output, err: error, pgroup: true,
                                    rlimit_data: memory, unsetenv_others: true)
    waiter = Process.detach(pid)

    unless waiter.join(seconds)
      stop(pid)
      waiter.join
      raise Stopped, "#{File.basename(args.first.to_s)} ran past #{seconds} seconds and was stopped"
    end

    waiter.value
  end

  def self.stop(pid)
    Process.kill("KILL", -pid)
  rescue Errno::ESRCH
    nil
  end
end
