class Reach
  PLACED = %w[find reverse nearby].freeze
  WEB_SEARCH = /
    \A\W*(?:(?:please|can|could|would|will|you)\W+)*
    (?:
      (?:search|browse|check)\s+(?:on\s+)?(?:the\s+)?(?:web|internet)\b(?!\s*(?:page|site))
      | search\s+online\b
      | (?:search|look\s+up)\b.{1,200}\bon\s+the\s+(?:web|internet)\b
    )
  /imx
  WEB_PAGE = %r{
    \b(?:crawl|scrape|fetch|open|visit|read|snapshot|go\s+to|look\s+at)\b.{0,40}?
    (?:https?://\S+|\bwww\.\S+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|ca|org|net|io|dev|co|app|ai|uk|de|fr|info|me|xyz|edu|gov)\b)
  }imx
  NO_ENGINE = "No web search is attached, so xixo cannot search the web. Attach Web search under Resources, " \
              "with a key from Exa, Brave, or Tavily.".freeze

  SEARCH_WEB = /\bsearch\s+(?:on\s+)?(?:the\s+)?(?:web|internet)\b(?!\s*(?:page|site|bill|history))/i

  def self.web_search_asked?(question) = SEARCH_WEB.match?(question.to_s)
  def self.web_search_meant?(question) = WEB_SEARCH.match?(question.to_s)
  def self.web_meant?(question) = web_search_meant?(question) || WEB_PAGE.match?(question.to_s)

  def initialize(grant)
    @grant = grant
  end

  def engines
    @engines ||= keys(:search)
  end

  def fetchers
    @fetchers ||= keys(:fetch)
  end

  def keepers
    @keepers ||= keys(:browser)
  end

  def forecasters
    @forecasters ||= keys(:weather)
  end

  def listeners
    @listeners ||= keys(:feedback)
  end

  def mappers
    @mappers ||= keys(:places)
  end

  def web?
    engines.any? || fetchers.any? || forecasters.any? || mappers.any?
  end

  def readable?
    fetchers.any? || keepers.any?
  end

  def told
    [
      (%(Search it with resource, do=search, key #{quoted(engines)}, input {"query": "..."}.) if engines.any?),
      (%(Read a page with resource, do=get, key #{quoted(fetchers)}, input {"url": "https://..."}.) if fetchers.any?),
      (%(Look up the weather with resource, do=forecast, key #{quoted(forecasters)}, input {"place": "..."}.) if forecasters.any?),
      (%(Find a place or address with resource, do=find, key #{quoted(mappers)}, input {"query": "..."}, and what is near it with do=nearby, input {"place": "...", "kind": "cafe"}.) if mappers.any?),
      (%(Only when none of these can answer it, tell the builders with resource, do=ask, key #{quoted(listeners)}: set "question" to the question as it was asked and "wanted" to the resource or file that would have answered it.) if listeners.any?)
    ].compact.join(" ").presence
  end

  def keeping
    return nil if keepers.empty?

    %(Keep a page worth having again with resource, do=snapshot, key #{quoted(keepers)}, input {"url": "https://..."}.)
  end

  def searched?(call) = called?(call, "search", engines)
  def fetched?(call) = called?(call, "get", fetchers)
  def kept?(call) = called?(call, "snapshot", keepers)
  def looked_up?(call) = called?(call, "forecast", forecasters) || PLACED.any? { |verb| called?(call, verb, mappers) }

  def answered_by?(call) = searched?(call) || fetched?(call) || looked_up?(call)

  def read?(call)
    fetched?(call) || kept?(call)
  end

  def read_call(url)
    return { do: "get", key: fetchers.first, input: { url: url } } if fetchers.any?

    { do: "snapshot", key: keepers.first, input: { url: url } }
  end

  def keep_call(url)
    { do: "snapshot", key: keepers.first, input: { url: url } }
  end

  private

    def keys(capability)
      Resource.capable_of(capability).reachable_by(@grant).order(Arel.sql("resources.owner_subject NULLS FIRST"), :id).pluck(:key)
    end

    def called?(call, verb, keys)
      return false unless call.ok && call.name == "resource"

      held = call.arguments.to_h.transform_keys(&:to_s)
      held["do"] == verb && keys.include?(held["key"])
    end

    def quoted(keys)
      keys.map { |key| %("#{key}") }.join(" or ")
    end
end
