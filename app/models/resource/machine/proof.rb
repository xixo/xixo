class Resource
  class Machine
    module Proof
      SENTENCE = "xixo reads this small file to see that the machine answers with its text.".freeze
      FILENAME = "xixo-proof.txt".freeze
      MIME = "text/plain".freeze
      WITHIN = 2.minutes
      ATTEMPTS = 3
      AGAIN_IN = 10.minutes

      module_function

      def due?(machine)
        machine.extractors.any? && !machine.proven?
      end

      def current?(machine, held = machine.proof)
        held["readers"] == machine.extractors && held["version"] == machine.machine["version"]
      end

      def prove!(machine)
        machine.proved!(read(machine))
      end

      def read(machine)
        staged = machine.upload(StringIO.new(SENTENCE))
        asked = { "source" => { "upload" => staged["upload"] }, "size" => SENTENCE.bytesize, "mime" => MIME,
                  "filename" => FILENAME, "settings" => Extraction.settings }
        text = machine.ask("extract", asked, within: WITHIN).to_h.dig("steps", "text", "result").to_s
        return told(machine, true) if text.include?(SENTENCE)

        told(machine, false, "#{machine.key} read the file as #{text.squish.truncate(80).inspect}")
      rescue Resource::Failed, Resource::Refused => e
        told(machine, false, e.message)
      ensure
        machine.forget(staged["upload"]) if staged
      end

      def told(machine, ok, error = nil)
        { "readers" => machine.extractors, "version" => machine.machine["version"], "ok" => ok,
          "at" => Time.current.utc.iso8601, "error" => error&.truncate(500) }.compact
      end
    end
  end
end
