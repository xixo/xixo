class Resource
  class Machine
    module Pages
      extend ActiveSupport::Concern

      VERB = "fetch".freeze
      FETCHED_WITHIN = 45.seconds
      MOST_REDIRECTS = 3
      REDIRECTS = [ 301, 302, 303, 307, 308 ].freeze

      Page = Data.define(:status, :headers, :body) do
        def type
          headers["content-type"].to_s.split(";").first.to_s.strip.downcase
        end

        def moved_to
          headers["location"] if REDIRECTS.include?(status)
        end
      end

      class_methods do
        def browsing!(key, grant)
          machine = active.find_by(key: key.to_s)
          if machine.nil? || !machine.operated_by?(grant)
            raise Resource::Refused, "no machine named #{key.to_s.truncate(100)} fetches pages for this token. Only a " \
                                     "machine's operators fetch pages through it"
          end

          unless machine.plans?("internet")
            raise Resource::Refused, "#{machine.key} fetches no web pages. An administrator turns on Internet access on its card"
          end

          machine
        end
      end

      def internet_state
        return nil if local? || !heard_from?
        return :outdated if machine["internet"].nil?
        return :locked unless machine["internet"]

        details.to_h.dig("plan", "internet") == true ? :on : :off
      end

      def page(url, headers: {}, limit: PublicFetch::MAX_BYTES)
        raise Resource::Refused, "#{key} fetches no web pages" unless plans?("internet")

        asked = { "url" => url.to_s, "headers" => headers, "limit" => limit }
        exchanged(VERB, asked, within: FETCHED_WITHIN) do |answer|
          held = answer.result.to_h
          file = Reading.new(self, answer.exchange, size: held["size"]).file

          Page.new(status: held["status"].to_i, headers: single(held["headers"]), body: file.read)
        ensure
          file&.close!
        end
      end

      def followed(url, headers: {}, limit: PublicFetch::MAX_BYTES)
        at = url.to_s

        (MOST_REDIRECTS + 1).times do
          got = page(at, headers: headers, limit: limit)

          if got.moved_to.present?
            at = URI.join(at, got.moved_to).to_s
            next
          end

          raise Resource::Failed, "#{key}: #{at} answered #{got.status}" unless got.status.between?(200, 299)

          return got
        end

        raise Resource::Failed, "#{key}: too many redirects from #{url}"
      rescue URI::Error
        raise Resource::Failed, "#{key}: #{at} sent a redirect to something that is not an address"
      end

      private

        def single(headers)
          headers.to_h.to_h do |name, values|
            listed = Array(values).grep(String)

            [ name.to_s.downcase, name.to_s.casecmp?("set-cookie") ? listed.first : listed.join(", ") ]
          end
        end
    end
  end
end
