require "net/http"
require "json"

module PoliteLookup
  extend ActiveSupport::Concern
  include PublicFetch

  AGENT = "xixo/1 ( https://github.com/xixo/xixo )".freeze
  BUSY = /answered (?:503|429)\z/
  MISSING = /answered (?:403|404|410)\z/
  TRIES = 3
  PICTURES = %w[image/jpeg image/png].freeze
  MOST_PICTURE = 2.megabytes

  class_methods do
    attr_writer :spacing

    def spacing
      @spacing || self::SPACING
    end

    def turn
      @turn ||= Mutex.new
    end

    def last_asked
      @last_asked ||= {}
    end
  end

  private

    def asked(address, params = {})
      target = params.empty? ? address : "#{address}?#{URI.encode_www_form(params)}"
      response = patiently(address) do
        over_http(target) { |uri| Net::HTTP::Get.new(uri, "Accept" => "application/json", "User-Agent" => AGENT) }
      end

      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      raise Resource::Unusable, "#{key}: #{URI.parse(address).host} did not answer with JSON"
    end

    def picture(address, missing: false)
      response = patiently(address) do
        over_http(address, redirects: 4) { |uri| Net::HTTP::Get.new(uri, "User-Agent" => AGENT) }
      end
      type = response["content-type"].to_s.split(";").first.to_s.strip.downcase
      body = response.body.to_s
      return nil unless PICTURES.include?(type) && body.bytesize.between?(1, MOST_PICTURE)

      { type: type, body: body }
    rescue Resource::Failed => e
      raise if missing && !e.message.match?(MISSING)

      nil
    end

    def patiently(address)
      tried = 0

      begin
        spaced(address)
        yield
      rescue Resource::Failed => e
        tried += 1
        raise unless e.message.match?(BUSY) && tried < TRIES

        sleep(self.class.spacing * 2 * tried)
        retry
      end
    end

    def spaced(address)
      host = URI.parse(address).host

      self.class.turn.synchronize do
        waited = self.class.last_asked[host]
        pause = waited ? self.class.spacing - (Process.clock_gettime(Process::CLOCK_MONOTONIC) - waited) : 0
        sleep(pause) if pause.positive?
        self.class.last_asked[host] = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
end
