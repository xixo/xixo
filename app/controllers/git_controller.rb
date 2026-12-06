class GitController < ApplicationController
  SERVICES = { "git-upload-pack" => "xixo:resources:read", "git-receive-pack" => "xixo:resources:command" }.freeze
  PUSH = "git-receive-pack".freeze
  REFS = "info/refs".freeze
  REALM = %(Basic realm="xixo", charset="UTF-8").freeze
  PROTOCOL = /\Aversion=[0-2]\z/
  MOST_SENT = Resource::Repository::MAX_PUSH + 1.megabyte
  CHUNK = 64.kilobytes
  PASSED = %w[Content-Type Cache-Control Expires Pragma].freeze

  rate_limit to: Rails.configuration.xixo.mcp_limit, within: 1.minute,
             by: -> { caller_key }, with: -> { too_many }

  include Granted

  skip_forgery_protection

  before_action :repository_for_service

  def refs
    serve(REFS)
  end

  def upload_pack
    serve("git-upload-pack")
  end

  def receive_pack
    serve(PUSH)
  end

  private

    def service
      @service ||= action_name == "refs" ? params[:service].to_s : "git-#{action_name.dasherize}"
    end

    def pushing?
      service == PUSH
    end

    def repository_for_service
      return plain(:forbidden, "xixo serves git over smart HTTP only. Use git 1.6.6 or later.") unless SERVICES.key?(service)
      return refused(:forbidden, "this sign-in does not carry #{SERVICES[service]}") unless grant.permits?(SERVICES[service])

      @repository = Resource::Repository.active.reachable_by(grant).find_by(key: named)
      return plain(:not_found, "There is no repository named #{named} here.") if @repository.nil?
      return if !pushing? || @repository.managed_by?(grant)

      refused(:forbidden, "only #{@repository.personal? ? 'its owner' : 'an administrator'} pushes to #{named}")
    end

    def named
      params[:repository].to_s.delete_suffix(".git")
    end

    def serve(path)
      @repository.prepare!
      before = @repository.held_refs if pushing? && path != REFS

      Tempfile.create([ "xixo-git", ".in" ], binmode: true) do |input|
        return plain(:payload_too_large, "A push to xixo is at most #{Resource::Repository::MAX_PUSH.to_fs(:human_size)}.") unless staged(input)

        output = @repository.on_machine? ? relayed(path, input) : local(path, input)
        return if output.nil?

        answer(output)
        noted_push(before) if before && response.status == 200
      end
    rescue Command::Stopped => e
      plain(:service_unavailable, "#{e.message}. Try again, or push less at once.")
    rescue Resource::Failed => e
      plain(:service_unavailable, Resource.told(e))
    end

    def noted_push(before)
      return @repository.pushed!(grant: grant, context: audit_context) if @repository.held_refs != before

      AuditEvent.record(channel: audit_channel, action: "push", status: "denied", grant: grant, context: audit_context,
                        detail: "git refused every ref the push named", told: "was refused #{named}")
    end

    def local(path, input)
      output = Tempfile.new([ "xixo-git", ".out" ], binmode: true)
      finished = backend(path, input, output)
      return output if finished.success?

      failed(output, finished)
      nil
    end

    def relayed(path, input)
      input.rewind

      @repository.served_on_machine(
        path: path, method: request.request_method, service: (service if path == REFS),
        content_type: request.headers["CONTENT_TYPE"], encoding: request.headers["Content-Encoding"],
        protocol: protocol["GIT_PROTOCOL"], user: grant.speaks_for, input: (input if request.post?)
      )
    end

    def staged(input)
      return true unless request.post?

      IO.copy_stream(request.body, input, MOST_SENT)
      return false unless request.body.read(1).nil?

      input.flush
      true
    end

    def backend(path, input, output)
      Tempfile.create([ "xixo-git", ".err" ]) do |error|
        status = Command.between("git", "http-backend", input: input.path, output: output.path, error: error.path,
                                                        env: cgi(path, input.size))
        @said = File.read(error.path).squish.truncate(300) unless status.success?
        status
      end
    end

    def cgi(path, size)
      Resource::Repository.environment.merge(
        "GIT_PROJECT_ROOT" => File.dirname(@repository.working_dir),
        "GIT_HTTP_EXPORT_ALL" => "1",
        "PATH_INFO" => "/#{File.basename(@repository.working_dir)}/#{path}",
        "REQUEST_METHOD" => request.request_method,
        "QUERY_STRING" => path == REFS ? "service=#{service}" : "",
        "CONTENT_TYPE" => request.headers["CONTENT_TYPE"].to_s,
        "REMOTE_USER" => grant.speaks_for.to_s,
        "REMOTE_ADDR" => request.remote_ip.to_s
      ).merge(sent(size)).merge(protocol)
    end

    def sent(size)
      return {} unless request.post?

      encoding = request.headers["Content-Encoding"].to_s
      { "CONTENT_LENGTH" => size.to_s, "HTTP_CONTENT_ENCODING" => encoding }.compact_blank
    end

    def protocol
      asked = request.headers["Git-Protocol"].to_s
      asked.match?(PROTOCOL) ? { "GIT_PROTOCOL" => asked } : {}
    end

    def answer(output)
      status, headers, offset = read_head(output.path)

      self.status = status
      headers.slice(*PASSED).each { |name, value| response.headers[name] = value }
      self.response_body = streamed(output, offset)
    end

    def read_head(path)
      status = 200
      headers = {}

      File.open(path, "rb") do |file|
        while (line = file.gets) && line.strip.present?
          name, value = line.split(":", 2).map(&:strip)
          name.casecmp?("Status") ? status = value.to_i : headers[name] = value
        end

        [ status, headers, file.pos ]
      end
    end

    def streamed(output, offset)
      Enumerator.new do |yielder|
        File.open(output.path, "rb") do |file|
          file.seek(offset)
          while (chunk = file.read(CHUNK))
            yielder << chunk
          end
        end
      ensure
        output.close!
      end
    end

    def failed(output, finished)
      output.close!
      Rails.logger.warn("git http-backend for #{@repository.key} ended with #{finished.exitstatus}: #{@said}")
      plain(:internal_server_error, "git could not answer for #{@repository.key}.")
    end

    def credentials
      scheme, presented = request.authorization.to_s.split(" ", 2)
      return nil if presented.blank?
      return "Bearer #{presented}" if scheme.casecmp?("Bearer")
      return nil unless scheme.casecmp?("Basic")

      password = Base64.decode64(presented).split(":", 2).second
      password.present? ? "Bearer #{password}" : nil
    end

    def caller_key
      presented = credentials
      held = presented ? "token:#{Digest::SHA256.hexdigest(presented)}" : "ip:#{request.remote_ip}"

      [ current_tenant&.id, held ].join(":")
    end

    def audit_channel
      "git"
    end

    def denied(error)
      super if credentials.present?
    end

    def refuse(_error)
      response.headers["WWW-Authenticate"] = REALM
      plain(:unauthorized, "Sign in with a xixo token as the password.")
    end

    def refused(status, said)
      AuditEvent.record(channel: audit_channel, action: pushing? ? "push" : "fetch", status: "denied",
                        grant: grant, context: audit_context, detail: said, told: "was refused #{named}")
      plain(status, "#{said.upcase_first}.")
    end

    def unavailable(error)
      plain(:service_unavailable, error.message)
    end

    def too_many
      plain(:too_many_requests, "Too many requests. Wait a minute, then try again.")
    end

    def plain(status, said)
      response.headers["Cache-Control"] = "no-store"
      render plain: "#{said}\n", status: status

      false
    end
end
