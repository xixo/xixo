import Foundation

public struct Podcast: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let author: String?
    public let artUrl: String?
    public let following: Bool
    public let latestAt: Date?

    public init(id: String, title: String, author: String? = nil, artUrl: String? = nil, following: Bool = true, latestAt: Date? = nil) {
        self.id = id
        self.title = title
        self.author = author
        self.artUrl = artUrl
        self.following = following
        self.latestAt = latestAt
    }
}

public struct FoundPodcast: Decodable, Identifiable, Hashable, Sendable {
    public let title: String
    public let author: String?
    public let address: String
    public let artUrl: String?
    public let podcastId: String?

    public var id: String { address }

    public static func isLink(_ typed: String) -> Bool {
        typed.wholeMatch(of: /\w+:\/\/\S+|[\w\-]+(\.[\w\-]+)+([\/?:]\S*)?/) != nil
    }
}

public struct PodcastCategory: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
}

public struct Episode: Codable, Identifiable, Hashable, Sendable {
    public struct Audio: Codable, Hashable, Sendable {
        public let id: String
        public let filename: String
        public let contentType: String
        public let contentUrl: String
    }

    public enum State: String, Sendable {
        case listed, saving, saved, failed
    }

    public let id: String
    public let podcastId: String
    public let title: String
    public let description: String?
    public let publishedAt: Date?
    public let seconds: Double?
    public let state: String
    public let error: String?
    public let place: Double
    public let finished: Bool
    public let playUrl: String
    public let audio: Audio?
    public let gist: String?
    public let podcast: Podcast?

    public var standing: State { State(rawValue: state) ?? .listed }

    public var media: Media {
        Media(id: "episode-\(id)", contentUrl: playUrl, thumbnailUrl: nil, hiresUrl: nil,
              filename: audio?.filename ?? title, contentType: audio?.contentType ?? "audio/mpeg", gone: false)
    }

    public var listened: String? {
        if finished { return "Finished" }
        if place < 1 { return seconds.map(Self.spoken) }
        if let seconds, seconds > place { return "\(Self.spoken(seconds - place)) left" }
        return "\(Self.spoken(place)) in"
    }

    public static func spoken(_ seconds: Double) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        guard minutes >= 60 else { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(rest) min"
    }
}

extension Operations {
    static let podcast = """
    fragment PodcastFields on Podcast { id title author artUrl following latestAt }
    """

    static let episode = """
    fragment EpisodeFields on Episode {
      id podcastId title description publishedAt seconds state error place finished playUrl
      audio { id filename contentType contentUrl }
    }
    """

    public struct PodcastsResult: Decodable, Sendable {
        public let podcasts: [Podcast]
    }

    public static let podcasts = Operation<Empty, PodcastsResult>(name: "Podcasts", document: """
    query Podcasts { podcasts { ...PodcastFields } }
    \(podcast)
    """)

    public struct TermVariables: Encodable, Sendable {
        public var term: String

        public init(term: String) {
            self.term = term
        }
    }

    public struct FoundPodcastsResult: Decodable, Sendable {
        public let foundPodcasts: [FoundPodcast]
    }

    public static let foundPodcasts = Operation<TermVariables, FoundPodcastsResult>(name: "FoundPodcasts", document: """
    query FoundPodcasts($term: String!) { foundPodcasts(term: $term) { title author address artUrl podcastId } }
    """)

    public struct TopPodcastsVariables: Encodable, Sendable {
        public var country: String
        public var category: String?

        public init(country: String, category: String?) {
            self.country = country
            self.category = category
        }
    }

    public struct TopPodcastsResult: Decodable, Sendable {
        public let topPodcasts: [FoundPodcast]
        public let podcastCategories: [PodcastCategory]
        public let podcastCountries: [String]
    }

    public static let topPodcasts = Operation<TopPodcastsVariables, TopPodcastsResult>(name: "TopPodcasts", document: """
    query TopPodcasts($country: String!, $category: ID) {
      topPodcasts(country: $country, category: $category) { title author address artUrl podcastId }
      podcastCategories { id name }
      podcastCountries
    }
    """)

    public struct EpisodesVariables: Encodable, Sendable {
        public var id: String
        public var saved: Bool
        public var limit: Int

        public init(id: String, saved: Bool, limit: Int) {
            self.id = id
            self.saved = saved
            self.limit = limit
        }
    }

    public struct EpisodesResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let artUrl: String?
            public let following: Bool
            public let description: String?
            public let error: String?
            public let episodes: [Episode]
        }

        public let podcast: Held?
    }

    public static let episodes = Operation<EpisodesVariables, EpisodesResult>(name: "Episodes", document: """
    query Episodes($id: ID!, $saved: Boolean, $limit: Int) {
      podcast(id: $id) { artUrl following description error episodes(saved: $saved, limit: $limit) { ...EpisodeFields } }
    }
    \(episode)
    """)

    public struct FollowVariables: Encodable, Sendable {
        public var address: String?
        public var id: String?

        public init(address: String? = nil, id: String? = nil) {
            self.address = address
            self.id = id
        }
    }

    public struct FollowResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let podcast: Podcast
        }

        public let followPodcast: Held
    }

    public static let followPodcast = Operation<FollowVariables, FollowResult>(name: "FollowPodcast", document: """
    mutation FollowPodcast($address: String, $id: ID) {
      followPodcast(input: { address: $address, id: $id }) { podcast { ...PodcastFields } }
    }
    \(podcast)
    """)

    public struct AddressVariables: Encodable, Sendable {
        public var address: String

        public init(address: String) {
            self.address = address
        }
    }

    public struct OpenPodcastResult: Decodable, Sendable {
        public let openPodcast: FollowResult.Held
    }

    public static let openPodcast = Operation<AddressVariables, OpenPodcastResult>(name: "OpenPodcast", document: """
    mutation OpenPodcast($address: String!) {
      openPodcast(input: { address: $address }) { podcast { ...PodcastFields } }
    }
    \(podcast)
    """)

    public struct UnfollowResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public struct Kept: Decodable, Sendable {
                public let id: String
            }

            public let podcast: Kept?
        }

        public let unfollowPodcast: Held
    }

    public static let unfollowPodcast = Operation<IdVariables, UnfollowResult>(name: "UnfollowPodcast", document: """
    mutation UnfollowPodcast($id: ID!) { unfollowPodcast(input: { id: $id }) { podcast { id } } }
    """)

    public struct SaveEpisodeResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public struct Saving: Decodable, Sendable {
                public let state: String
            }

            public let episode: Saving
        }

        public let saveEpisode: Held
    }

    public static let saveEpisode = Operation<IdVariables, SaveEpisodeResult>(name: "SaveEpisode", document: """
    mutation SaveEpisode($id: ID!) { saveEpisode(input: { id: $id }) { episode { state } } }
    """)

    public struct PlaceVariables: Codable, Equatable, Sendable {
        public var episodeId: String
        public var seconds: Double
        public var finished: Bool

        public init(episodeId: String, seconds: Double, finished: Bool) {
            self.episodeId = episodeId
            self.seconds = seconds
            self.finished = finished
        }
    }

    public struct PlaceResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public struct Kept: Decodable, Sendable {
                public let place: Double
            }

            public let episode: Kept
        }

        public let keepPlace: Held
    }

    public static let keepPlace = Operation<PlaceVariables, PlaceResult>(name: "KeepPlace", document: """
    mutation KeepPlace($episodeId: ID!, $seconds: Float!, $finished: Boolean) {
      keepPlace(input: { episodeId: $episodeId, seconds: $seconds, finished: $finished }) { episode { place } }
    }
    """)
}
