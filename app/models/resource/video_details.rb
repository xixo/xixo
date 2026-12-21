class Resource
  class VideoDetails < Resource
    include PoliteLookup

    OPEN = "open".freeze
    PROVIDERS = [ OPEN ].freeze
    TVMAZE = "https://api.tvmaze.com".freeze
    WIKIDATA = "https://www.wikidata.org/w/api.php".freeze
    WIKIPEDIA = "https://en.wikipedia.org/api/rest_v1/page/summary".freeze
    POSTER_HOSTS = %w[static.tvmaze.com upload.wikimedia.org].freeze
    SPACING = 0.6
    CANDIDATES = 10
    CLEARLY_AHEAD = 20
    FILMS = %w[Q11424 Q24869 Q506240 Q202866 Q93204 Q226730 Q24862 Q29168811 Q20650540].freeze
    ITEM = /\AQ\d{1,12}\z/
    HOUR = "http://www.wikidata.org/entity/Q25235".freeze
    COUNTRIES = { "UK" => "GB" }.freeze
    MOST_CAST = 12
    MOST_DIRECTORS = 3
    MOST_GENRES = 6
    MOST_EPISODES = 2000
    MOST_SUMMARY = 2000
    MOST_EPISODE_SUMMARY = 600

    serves :video

    class << self
      def attaching
        {
          label: "Movie and TV details",
          blurb: "Fills in what your movies and TV episodes are missing: the title, year, summary, cast, and a poster. " \
                 "xixo sends each show's name to TVmaze, and each movie's title and year to Wikidata and Wikipedia. " \
                 "Attached for everyone, it looks up every video in the catalog, whoever the files belong to. " \
                 "Attached for you alone, it looks up the videos you can see. No file is changed.",
          names: "A name for it",
          fields: [
            field("provider", "Provider", kind: "choice", value: OPEN,
                  options: [ { value: OPEN, label: "TVmaze and Wikidata" } ]),
            field("posters", "Fetch posters", kind: "boolean", value: "true",
                  help: "Fetches a poster for each show from TVmaze and for each movie from Wikipedia.")
          ]
        }
      end

      def command_schema
        { movie: { title: "string", year: "integer?" }, show: { name: "string", year: "integer?", country: "string?" } }
      end

      def picked_show(listed, name:, year: nil, country: nil)
        wanted = matchable(name)
        country = COUNTRIES.fetch(country.to_s.upcase, country.to_s.upcase).presence
        fitting = Array(listed).filter_map { |hit| hit["show"] if hit.is_a?(Hash) && hit["show"].is_a?(Hash) }
                               .select { |show| matchable(show["name"]) == wanted }
        fitting = fitting.select { |show| show["premiered"].to_s[0, 4].to_i == year } if year
        fitting = fitting.select { |show| shown_in(show) == country } if country
        first, second = fitting.sort_by { |show| -show["weight"].to_i }
        first if first && (second.nil? || first["weight"].to_i - second["weight"].to_i >= CLEARLY_AHEAD)
      end

      def shown_in(show)
        (show.dig("network", "country", "code") || show.dig("webChannel", "country", "code")).to_s.upcase
      end

      def picked_film(entities, title:, year: nil)
        wanted = matchable(title)
        named = Array(entities).select do |entity|
          entity.is_a?(Hash) && claimed(entity, "P31").intersect?(FILMS) && names(entity).any? { |name| matchable(name) == wanted }
        end
        return (named.one? ? named.first : nil) if year.nil?

        exact = named.select { |entity| released(entity) == year }
        near = named.select { |entity| released(entity) && (released(entity) - year).abs == 1 }
        return exact.first if exact.one?

        exact.empty? && near.one? ? near.first : nil
      end

      def names(entity)
        [ label(entity), *%w[en mul].flat_map { |language| Array(entity.dig("aliases", language)) }.map { |held| held["value"] if held.is_a?(Hash) } ]
          .compact
      end

      def label(entity)
        entity.dig("labels", "en", "value") || entity.dig("labels", "mul", "value")
      end

      def matchable(name)
        Track.plain(name.to_s.delete("'’").gsub("&", " and "))
      end

      def released(entity)
        statements(entity, "P577").filter_map { |value| value["time"].to_s[/\A\+(\d{4})-/, 1]&.to_i if value.is_a?(Hash) }.min
      end

      def claimed(entity, property)
        statements(entity, property).filter_map { |value| value["id"] if value.is_a?(Hash) && value["id"].to_s.match?(ITEM) }
      end

      def statements(entity, property)
        Array(entity.dig("claims", property)).filter_map { |claim| claim.dig("mainsnak", "datavalue", "value") if claim.is_a?(Hash) }
      end

      def plain_text(html)
        Loofah.html5_fragment(html.to_s).text(encode_special_chars: false).squish.presence
      end
    end

    validate :it_names_a_provider

    def provider
      details.to_h["provider"].presence || OPEN
    end

    def fetches_posters?
      ActiveModel::Type::Boolean.new.cast(details.to_h.fetch("posters", "true")) != false
    end

    def check!
      asked("#{TVMAZE}/search/shows", q: "Doctor Who")
      true
    end

    def command_movie(title:, year: nil)
      movie(title: title, year: year)&.except(:poster) || { found: false }
    end

    def command_show(name:, year: nil, country: nil)
      show(name: name, year: year, country: country)&.except(:poster, :episodes) || { found: false }
    end

    def show(name:, year: nil, country: nil)
      wanted = name.to_s.squish
      raise ArgumentError, "#{key}: show needs a name" if wanted.empty?

      best = self.class.picked_show(asked("#{TVMAZE}/search/shows", q: wanted), name: wanted, year: year, country: country)
      return nil if best.nil? || !best["id"].is_a?(Integer)

      described_show(asked("#{TVMAZE}/shows/#{best['id']}", [ %w[embed[] episodes], %w[embed[] cast] ]))
    end

    def movie(title:, year: nil)
      wanted = title.to_s.squish
      raise ArgumentError, "#{key}: movie needs a title" if wanted.empty?

      best = film_among(labeled_ids(wanted), wanted, year) || film_among(searched_ids(wanted), wanted, year) or return nil

      described_film(best)
    end

    private

      def film_among(ids, title, year)
        return nil if ids.empty?

        held = entities(ids, props: "labels|aliases|claims|sitelinks")
        self.class.picked_film(ids.filter_map { |id| held[id] }, title: title, year: year)
      end

      def labeled_ids(title)
        found = asked(WIKIDATA, action: "wbsearchentities", search: title, language: "en", uselang: "en", type: "item",
                                limit: CANDIDATES, format: "json")
        Array(found["search"]).filter_map { |hit| hit["id"] if hit.is_a?(Hash) && hit["id"].to_s.match?(ITEM) }.uniq
      end

      def searched_ids(title)
        found = asked(WIKIDATA, action: "query", list: "search", srsearch: "#{title.delete('"')} haswbstatement:P31=#{FILMS.first}",
                                srlimit: CANDIDATES, srprop: "", format: "json")
        Array(found.dig("query", "search")).filter_map { |hit| hit["title"] if hit.is_a?(Hash) && hit["title"].to_s.match?(ITEM) }.uniq
      end

      def described_show(held)
        cast = Array(held.dig("_embedded", "cast")).filter_map do |credit|
          next unless credit.is_a?(Hash) && credit.dig("person", "name").present?

          { "name" => said(credit.dig("person", "name")), "as" => said(credit.dig("character", "name")) }.compact
        end
        episodes = Array(held.dig("_embedded", "episodes")).filter_map do |episode|
          next unless episode.is_a?(Hash) && episode["season"].is_a?(Integer) && episode["number"].is_a?(Integer)

          { "season" => episode["season"], "number" => episode["number"], "title" => said(episode["name"]),
            "aired" => episode["airdate"].to_s[/\A\d{4}-\d\d-\d\d\z/],
            "summary" => self.class.plain_text(episode["summary"])&.truncate(MOST_EPISODE_SUMMARY) }.compact
        end

        {
          id: "tvmaze:#{held['id']}",
          title: said(held["name"]),
          year: held["premiered"].to_s[/\A(?:19|20)\d\d/]&.to_i,
          summary: self.class.plain_text(held["summary"])&.truncate(MOST_SUMMARY),
          genres: Array(held["genres"]).grep(String).first(MOST_GENRES),
          runtime: [ held["runtime"], held["averageRuntime"] ].find { |minutes| minutes.is_a?(Integer) },
          cast: cast.first(MOST_CAST),
          directors: [],
          episodes: episodes.first(MOST_EPISODES),
          poster: fetches_posters? ? poster(held.dig("image", "original") || held.dig("image", "medium")) : nil
        }
      end

      def described_film(entity)
        cast_ids = self.class.claimed(entity, "P161").first(MOST_CAST)
        director_ids = self.class.claimed(entity, "P57").first(MOST_DIRECTORS)
        genre_ids = self.class.claimed(entity, "P136").first(MOST_GENRES)
        labels = labeled(cast_ids + director_ids + genre_ids)
        page = article(entity.dig("sitelinks", "enwiki", "title"))

        {
          id: "wikidata:#{entity['id']}",
          title: said(self.class.label(entity)),
          year: self.class.released(entity),
          summary: page&.dig("extract").to_s.squish.truncate(MOST_SUMMARY).presence,
          genres: genre_ids.filter_map { |id| labels[id]&.delete_suffix(" film") },
          runtime: runtime(entity),
          cast: cast_ids.filter_map { |id| labels[id] && { "name" => labels[id] } },
          directors: director_ids.filter_map { |id| labels[id] },
          episodes: [],
          poster: fetches_posters? && page ? poster(page.dig("originalimage", "source") || page.dig("thumbnail", "source")) : nil
        }
      end

      def entities(ids, props:)
        held = asked(WIKIDATA, action: "wbgetentities", ids: ids.join("|"), props: props, languages: "en|mul", sitefilter: "enwiki",
                               format: "json")["entities"]
        held.is_a?(Hash) ? held : {}
      end

      def labeled(ids)
        return {} if ids.empty?

        entities(ids.uniq, props: "labels").transform_values { |entity| said(self.class.label(entity)) if entity.is_a?(Hash) }.compact
      end

      def article(title)
        return nil if title.blank?

        held = asked("#{WIKIPEDIA}/#{ERB::Util.url_encode(title.tr(' ', '_'))}")
        held.is_a?(Hash) && held["type"] != "disambiguation" ? held : nil
      rescue Resource::Failed
        nil
      end

      def runtime(entity)
        Array(entity.dig("claims", "P2047")).each do |claim|
          value = claim.dig("mainsnak", "datavalue", "value") if claim.is_a?(Hash)
          next unless value.is_a?(Hash)

          amount = value["amount"].to_s.to_f
          minutes = value["unit"] == HOUR ? amount * 60 : amount
          return minutes.round if minutes.between?(1, 1000)
        end
        nil
      end

      def poster(address)
        uri = URI.parse(address.to_s)
        return nil unless uri.is_a?(URI::HTTPS) && POSTER_HOSTS.include?(uri.host)

        picture(uri.to_s)
      rescue URI::InvalidURIError
        nil
      end

      def said(value)
        value.to_s.squish.truncate(Track::MOST).presence
      end

      def it_names_a_provider
        errors.add(:details, "must name a provider: #{PROVIDERS.join(', ')}") unless PROVIDERS.include?(provider)
      end
  end
end
