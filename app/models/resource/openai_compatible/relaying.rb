require "net/http"

class Resource
  class OpenaiCompatible
    module Relaying
      extend ActiveSupport::Concern

      RELAY_SLACK = 15
      UNKNOWN_VERB = /does not know the verb|args do not fit|passes on only what xixo asks/
      NOT_YET = /runs no model server of that kind|ask again later/
      FORM = "multipart/".freeze

      module Held
        attr_writer :held

        def read_body(*) = @held
        def body = @held
      end

      def relayed_by
        return via if via.is_a?(Resource::Machine)

        held = Resource::Machine.holding([ self ])[id]
        held unless held.nil? || held.local?
      end

      def ready?
        return false if down?

        machine = relayed_by
        machine.present? && machine.connected? && machine.offers?("models")
      end

      private

        def relayed(machine, uri, timeout, reading, request)
          relayable!(machine)

          asked = { "port" => uri.port, "method" => request.method, "path" => uri.request_uri,
                    "authorization" => request["Authorization"], "within" => timeout }
          staged = carried(machine, request)

          answered = machine.ask("relay", asked.merge(staged).compact, within: (timeout + RELAY_SLACK).seconds).to_h

          held_response(answered, reading)
        rescue Resource::Machine::Refusal => e
          raise Resource::Unusable, "#{key}: update xixo link on #{machine.key} by running the link-up command on it again" if e.message.match?(UNKNOWN_VERB)

          raise Resource::Unreachable, e.message if e.message.match?(NOT_YET)

          raise Resource::Failed, e.message
        ensure
          machine.forget(staged["upload"]) if staged && staged["upload"]
        end

        def relayable!(machine)
          unless machine.connected?
            raise Resource::Offline, "#{key}: #{machine.key} is offline, so xixo cannot reach the model server on it"
          end

          return if machine.offers?("models")

          raise Resource::Unusable, "#{key}: #{machine.key} does not let xixo use its model servers. Turn on models for it on its card"
        end

        def carried(machine, request)
          return { "body" => request.body } unless request["Content-Type"].to_s.start_with?(FORM)

          machine.upload(StringIO.new(request.body.to_s.b)).merge("content_type" => request["Content-Type"])
        end

        def held_response(answered, reading)
          status = answered["status"].to_i
          body = answered["body"].to_s
          raise Resource::Failed, "#{key}: the model server sent more than #{MAX_BYTES} bytes" if body.bytesize > MAX_BYTES

          response = (Net::HTTPResponse::CODE_TO_OBJ[status.to_s] || Net::HTTPUnknownResponse).new("1.1", status.to_s, "")
          response["Content-Type"] = answered["content_type"].to_s if answered["content_type"].present?
          response.extend(Held).held = body
          reading.from(response) << body if reading && response.is_a?(Net::HTTPSuccess)
          response
        end
    end
  end
end
