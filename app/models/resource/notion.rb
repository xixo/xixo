class Resource
  class Notion < Api
    API = "https://api.notion.com/v1".freeze
    VERSION = "2022-06-28".freeze
    DEPTH = 3
    SKEW = 5.minutes
    BLOCKS = 100
    MAX_BLOCKS = 2_000
    UNTITLED = "Untitled".freeze
    ID = /\A\h{8}-?\h{4}-?\h{4}-?\h{4}-?\h{12}\z/

    PREFIXES = {
      "heading_1" => "# ", "heading_2" => "## ", "heading_3" => "### ",
      "bulleted_list_item" => "- ", "numbered_list_item" => "1. ",
      "to_do" => "- [ ] ", "quote" => "> "
    }.freeze

    def self.api
      API
    end

    def self.service
      "Notion"
    end

    def self.attaching
      {
        label: "Notion",
        blurb: "The Notion pages you choose to share with xixo, so you can search them.",
        names: "A name for it",
        fields: [
          token_field("An integration secret",
                      help: "In Notion, open Settings, then Integrations, and make an internal integration. Copy its " \
                            "secret here. Then connect the integration to each page you want xixo to read.",
                      placeholder: "ntn_…"),
          field("query", "Only pages matching", help: "Leave it empty to read every shared page.")
        ]
      }
    end

    def self.command_schema
      {
        list: { query: "string?", limit: "integer?" },
        get: { id: "string" },
        keep: { id: "string" }
      }
    end

    def check!
      bot = api_get("/users/me")

      raise Resource::Unusable, "#{key}: the secret names no integration" if bot["id"].blank?

      true
    end

    def self.walks_changes?
      true
    end

    def each_page(cursor: nil, prefix: nil, walk: nil)
      since = walk&.since.to_h["edited"]&.then { |stamp| Time.zone.parse(stamp) }
      walk&.reached({ "edited" => SKEW.ago.utc.iso8601 }, first: true)
      held = cursor.presence

      loop do
        found = search(held)
        pages = Array(found["results"]).select { |result| result["object"] == "page" }
        fresh = since ? pages.select { |page| edited_since?(page, since) } : pages
        held = found["next_cursor"]

        yield fresh, held if fresh.any?

        break if fresh.size < pages.size
        break unless found["has_more"] && held.present?
      end
    end

    def object_for(id)
      wanted = id.to_s.delete_prefix("pages/")

      raise ArgumentError, "#{id} is not a Notion page id" unless wanted.match?(ID)

      page = api_get("/pages/#{wanted}")

      if page["object"] != "page" || page["archived"] || page["in_trash"]
        raise Api::Gone, "#{key}: #{id} is not a page Notion still has"
      end

      page
    end

    def locator_for(page)
      {
        "id" => page["id"],
        "url" => page["url"],
        "title" => title_for(page),
        "last_edited_time" => page["last_edited_time"],
        "parent" => page.dig("parent", "type")
      }
    end

    def locator_key_for(page)
      return page.to_s unless page.is_a?(Hash)

      "pages/#{page['id']}"
    end

    def version_for(locator)
      locator.to_h["last_edited_time"].presence
    end

    def mime_for(_page)
      "text/markdown"
    end

    def title_for(page)
      return page.to_s unless page.is_a?(Hash)

      titled(page).presence || UNTITLED
    end

    def download(locator)
      id = locator.fetch("id")
      @unread = Hash.new(0)
      text = flattened(locator["title"], written(id))

      left_out
      StringIO.new(text)
    end

    def command_list(query: nil, limit: nil)
      count = (limit || 30).to_i.clamp(1, BLOCKS)
      found = search(nil, query: query, page_size: count)

      {
        "pages" => Array(found["results"]).select { |result| result["object"] == "page" }
                                          .first(count).map { |page| described(page) }
      }
    end

    def command_keep(id:) = kept(id)

    def command_get(id:)
      page = object_for(id)

      described(page).merge("text" => written(page["id"]))
    end

    private

      def headers
        super.merge("Notion-Version" => VERSION)
      end

      def edited_since?(page, since)
        edited = Time.zone.parse(page["last_edited_time"].to_s)
        edited.nil? || edited >= since
      end

      def search(cursor, query: nil, page_size: BLOCKS)
        body = {
          page_size: page_size,
          filter: { value: "page", property: "object" },
          sort: { direction: "descending", timestamp: "last_edited_time" }
        }

        wanted = query.presence || details["query"].presence
        body[:query] = wanted if wanted
        body[:start_cursor] = cursor if cursor.present?

        api_post("/search", body)
      end

      def written(id, depth: DEPTH)
        return "" if depth.zero?

        blocks(id).map { |block| said(block, depth) }.compact_blank.join("\n")
      end

      def blocks(id, cursor = nil, held = [])
        found = api_get("/blocks/#{id}/children", page_size: BLOCKS, start_cursor: cursor)
        held += Array(found["results"])

        more = found["has_more"] && found["next_cursor"].present?
        @unread["cut"] += 1 if more && held.length >= MAX_BLOCKS && @unread
        return held unless more && held.length < MAX_BLOCKS

        blocks(id, found["next_cursor"], held)
      rescue Api::Gone
        held
      end

      def said(block, depth)
        type = block["type"].to_s
        line = spoken(block.dig(type, "rich_text"))
        line = "#{PREFIXES[type]}#{line}" if line.present?
        line = child_title(block, type) if line.blank?

        return line if block["has_children"].blank?

        @unread["deep"] += 1 if depth == 1 && @unread
        [ line, indented(written(block["id"], depth: depth - 1)) ].compact_blank.join("\n")
      end

      def left_out
        cut, deep = @unread.values_at("cut", "deep")
        @unread = nil

        if cut.positive?
          dropped!("blocks", "read the first #{MAX_BLOCKS.to_fs(:delimited)} blocks of " \
                             "#{cut} #{'list'.pluralize(cut)} that #{cut == 1 ? 'holds' : 'hold'} more")
        end

        return unless deep.positive?

        dropped!("nesting", "left out what is nested under #{deep} #{'block'.pluralize(deep)} " \
                            "#{DEPTH} levels down")
      end

      def child_title(block, type)
        block.dig(type, "title") if type.start_with?("child_")
      end

      def indented(text)
        text.to_s.lines.map { |line| line.strip.empty? ? line : "  #{line}" }.join
      end

      def spoken(rich_text)
        Array(rich_text).map { |span| span["plain_text"] }.join.strip
      end

      def titled(page)
        property = Array(page["properties"].to_h.values).find { |held| held["type"] == "title" }

        spoken(property.to_h["title"])
      end

      def described(page)
        {
          "id" => page["id"],
          "title" => title_for(page),
          "url" => page["url"],
          "last_edited_time" => page["last_edited_time"]
        }
      end
  end
end
