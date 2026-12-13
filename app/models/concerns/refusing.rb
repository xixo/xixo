module Refusing
  extend ActiveSupport::Concern

  private

    def reason_given(response)
      body = JSON.parse(response.body.to_s[0, 4096])
      body = {} unless body.is_a?(Hash)
      error = body["error"]
      [ body["message"], error, error.is_a?(Hash) ? error["message"] : nil ]
        .find { |said| said.is_a?(String) && said.present? } || "no reason given"
    rescue JSON::ParserError
      response.body.to_s.squish.truncate(120).presence || "no reason given"
    end
end
