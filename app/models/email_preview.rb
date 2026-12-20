class EmailPreview
  MIME = "message/rfc822".freeze
  EARLIER = "\n## Earlier in the thread\n".freeze
  HEADER_LINE = /\A(From|To|Cc|Date|Subject): /
  OPENING = 240

  attr_reader :feed

  def self.of(feed)
    new(feed) if feed.mime == MIME
  end

  def initialize(feed)
    @feed = feed
    @analysis = feed.analysis
  end

  def sender
    name, address = first_from
    name.presence || address
  end

  def sender_address
    first_from.last
  end

  def subject
    headers["subject"].presence
  end

  def sent_at
    feed.sent_at
  end

  def opening
    text = step("text")
    return nil unless text.is_a?(String)

    body = text.split(EARLIER, 2).first.to_s
    paragraphs = body.split(/\n{2,}/)
    paragraphs.shift if paragraphs.first.to_s.lines.all? { |line| line.match?(HEADER_LINE) }
    paragraphs.join(" ").squish.truncate(OPENING, separator: " ").presence
  end

  def attachments
    held = step("attachments")
    held.is_a?(Array) ? held.size : 0
  end

  def thread_ids
    held = step("thread")
    held.is_a?(Hash) ? Array(held["ids"]).grep(String).first(Feed::THREAD_IDS) : []
  end

  private

    def headers
      held = step("headers")
      held.is_a?(Hash) ? held : {}
    end

    def step(name)
      @analysis&.step_result(name)
    end

    def first_from
      @first_from ||= begin
        from = headers["from"].to_s.strip
        if (named = from.match(/\A"?([^"<]*?)"?\s*<([^>]+)>/))
          [ named[1].strip, named[2].strip ]
        else
          [ nil, from.split(",").first.to_s.strip.presence ]
        end
      end
    end
end
