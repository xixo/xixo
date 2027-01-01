require "test_helper"

class EmailReadingTest < ActiveSupport::TestCase
  PIXEL = Base64.strict_encode64("GIF89a\x01\x00\x01\x00\x00\x00\x00;".b)

  def composed(html: nil, text: nil)
    mail = Mail.new
    mail.from = "Ada <ada@example.com>"
    mail.to = "me@example.com"
    mail.subject = "Hello"
    if text
      mail.content_type = "text/plain; charset=UTF-8"
      mail.body = text
    end
    if html
      mail.html_part = Mail::Part.new(content_type: "text/html; charset=UTF-8", body: html)
      mail.attachments.inline["logo.gif"] = { mime_type: "image/gif", content: Base64.decode64(PIXEL) }
    end
    mail
  end

  def read(mail, remote: false)
    EmailReading.new(mail.to_s).read(remote: remote)
  end

  test "scripts, forms, frames, and handlers are removed" do
    html = <<~HTML
      <p onclick="steal()">Hi</p><script>steal()</script><iframe src="https://evil.example"></iframe>
      <form action="https://evil.example"><input name="password"></form><a href="javascript:steal()">bad</a>
      <style>body { background: url(https://track.example/s.gif) }</style><link rel="stylesheet" href="https://evil.example/c.css">
    HTML
    shown = read(composed(html: html)).html

    assert_includes shown, "Hi"
    %w[<script steal() <iframe <form <input javascript: onclick track.example evil.example].each do |left|
      assert_not_includes shown, left
    end
  end

  test "remote images stay out until asked for, and are counted" do
    html = <<~HTML
      <img src="https://track.example/open.gif?u=1"><img src="//cdn.example/a.png">
      <table><tr><td background="https://cdn.example/bg.png" style="background-image: url('https://cdn.example/b.png')">x</td></tr></table>
    HTML
    blocked = read(composed(html: html))
    allowed = read(composed(html: html), remote: true)

    assert_equal 4, blocked.remote_images
    assert_not_includes blocked.html, "track.example/open.gif"
    assert_not_includes blocked.html, "cdn.example"
    assert_includes blocked.html, "img-src data:;"
    assert_includes allowed.html, "track.example/open.gif"
    assert_includes allowed.html, "img-src data: https: http:"
  end

  test "an image inside the message shows without the network" do
    mail = composed(html: %(<img src="cid:logo@xixo.test">))
    mail.attachments.first.content_id = "<logo@xixo.test>"
    shown = read(mail)

    assert_includes shown.html, "data:image/gif;base64,#{PIXEL}"
    assert_equal 0, shown.remote_images
  end

  test "links open in a new tab and send no referrer" do
    shown = read(composed(html: %(<a href="https://example.com/a">a</a>))).html

    assert_includes shown, %(target="_blank")
    assert_includes shown, %(rel="noopener noreferrer")
    assert_includes shown, %(<meta name="referrer" content="no-referrer">)
  end

  test "a message laid out with tables runs to the edges, and a written one keeps its margin" do
    laid = read(composed(html: '<table role="presentation" width="600"><tr><td>Sale</td></tr></table>'))
    written = read(composed(html: "<p>See you Friday</p>"))

    assert_includes laid.html, '<body class="designed">'
    assert_includes written.html, "<body>"
  end

  test "a plain text email is shown as text, escaped" do
    shown = read(composed(text: "Line one\n<b>not bold</b>")).html

    assert_includes shown, %(<pre class="plain">Line one\n&lt;b&gt;not bold&lt;/b&gt;</pre>)
  end

  test "a message read once is kept sealed, and the next read does not ask the mailbox" do
    asked = 0
    bytes = composed(text: "Kept \xC3\xA9".b).to_s.b
    reference = Struct.new(:id, :tenant_id, :locator_key, :asks) do
      def nearest(_grant) = self
      def download = asks.call
    end.new(SecureRandom.random_number(1 << 40), 1, "INBOX/1/#{SecureRandom.hex(4)}", -> { asked += 1; StringIO.new(bytes) })
    feed = Struct.new(:reference, :references).new(reference, [])

    first = EmailReading.source(feed, nil)
    again = EmailReading.source(feed, nil)

    assert_equal bytes, first
    assert_equal bytes, again.b
    assert_equal 1, asked
    assert_not_includes Rails.cache.read(EmailReading.kept_at(reference)).to_s.b, "Kept"
  end

  test "a message larger than the kept size is read from the mailbox each time" do
    asked = 0
    bytes = ("x" * (EmailReading::MOST_KEPT + 1)).b
    reference = Struct.new(:id, :tenant_id, :locator_key, :asks) do
      def nearest(_grant) = self
      def download = asks.call
    end.new(SecureRandom.random_number(1 << 40), 1, "INBOX/1/#{SecureRandom.hex(4)}", -> { asked += 1; StringIO.new(bytes) })
    feed = Struct.new(:reference, :references).new(reference, [])

    2.times { EmailReading.source(feed, nil) }

    assert_equal 2, asked
  end
end
