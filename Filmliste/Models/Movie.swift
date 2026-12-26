import Foundation
import SwiftData

// MARK: - Media Type
enum MediaType: String, Codable, CaseIterable, Identifiable, Sendable {
    case movie
    case tv

    var id: String { rawValue }
    var label: String { self == .movie ? "Film" : "Serie" }
    var pluralLabel: String { self == .movie ? "Filme" : "Serien" }
    var symbol: String { self == .movie ? "film" : "tv" }
}

// MARK: - Streaming Provider Info
struct StreamingProvider: Codable, Hashable, Sendable, Identifiable {
    enum AvailabilityType: String, Codable, Hashable, Sendable {
        case flatrate = "Stream"
        case free = "Gratis"
        case ads = "Mit Werbung"
        case rent = "Leihen"
        case buy = "Kaufen"
        case cinema = "Kino"
    }

    var id: String
    var name: String
    var logoURL: String?
    var availabilityType: AvailabilityType

    init(
        id: String,
        name: String,
        logoURL: String? = nil,
        availabilityType: AvailabilityType = .flatrate
    ) {
        self.id = id
        self.name = name
        self.logoURL = logoURL
        self.availabilityType = availabilityType
    }

    var isStreaming: Bool {
        availabilityType == .flatrate || availabilityType == .free || availabilityType == .ads
    }
}

// MARK: - Magnet Link Item (Magnet-URIs only)
struct MagnetLinkItem: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var title: String
    var magnetURI: String
    var quality: String
    var sizeFormatted: String
    var seeders: Int?
    var sourceName: String
    // v2 (optional for backwards-compatible decoding)
    var peers: Int?
    var sizeBytes: Int64?
    var addedManually: Bool?

    init(
        id: String = UUID().uuidString,
        title: String,
        magnetURI: String,
        quality: String = "",
        sizeFormatted: String = "",
        seeders: Int? = nil,
        sourceName: String = "Indexer",
        peers: Int? = nil,
        sizeBytes: Int64? = nil,
        addedManually: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.magnetURI = magnetURI
        self.quality = quality
        self.sizeFormatted = sizeFormatted
        self.seeders = seeders
        self.sourceName = sourceName
        self.peers = peers
        self.sizeBytes = sizeBytes
        self.addedManually = addedManually
    }

    var isValidMagnet: Bool {
        magnetURI.lowercased().hasPrefix("magnet:?")
    }

    /// Lowercased BitTorrent info hash extracted from the magnet URI (used for de-duplication).
    var infoHash: String? {
        let lower = magnetURI.lowercased()
        guard let range = lower.range(of: "urn:btih:") else { return nil }
        let tail = lower[range.upperBound...]
        let hash = tail.prefix { $0.isLetter || $0.isNumber }
        return hash.isEmpty ? nil : String(hash)
    }

    /// Size in bytes – explicit value or parsed from the formatted label.
    var resolvedSizeBytes: Int64 {
        if let sizeBytes, sizeBytes > 0 { return sizeBytes }
        return MagnetURIBuilder.parseSize(sizeFormatted)
    }
}

// MARK: - Season Info (TV)
struct SeasonInfo: Codable, Hashable, Sendable, Identifiable {
    var number: Int
    var name: String
    var episodeCount: Int
    var airYear: Int?

    var id: Int { number }
}

// MARK: - SwiftData Persistent Entity (Movies & Series)
/// The class keeps its original name `Movie` so existing stores migrate automatically (lightweight migration).
@Model
final class Movie {
    @Attribute(.unique) var id: UUID
    var tmdbID: Int?
    var imdbID: String?

    var title: String
    var originalTitle: String
    var releaseYear: Int
    /// Movies: total runtime. Series: average episode runtime.
    var runtimeMinutes: Int
    var overview: String
    var posterURL: String
    var backdropURL: String
    var director: String

    /// IMDb 0.0 - 10.0 score (exact via OMDb, otherwise TMDB estimate – see `imdbIsEstimated`)
    var imdbRating: Double?
    /// TMDB percentage 0 - 100
    var tmdbRatingPercent: Int?

    // User List & Tracking State
    var isWatchlist: Bool
    var isWatched: Bool
    var watchedDate: Date?
    var isRewatch: Bool
    /// Personal rating 1.0 - 10.0 in 0.5 steps
    var userRating: Double?
    var userComment: String
    var isFavorite: Bool
    var addedAt: Date

    // Fast filter flags
    var hasStreaming: Bool
    var hasMagnetLinks: Bool

    // JSON-encoded payloads
    var genresData: Data
    var castData: Data
    var streamingProvidersData: Data
    var magnetLinksData: Data

    // MARK: v2 attributes (defaults enable automatic lightweight migration)
    var mediaTypeRaw: String = "movie"
    /// 1 = legacy 5-star scale, 2 = 1–10 scale
    var ratingScaleVersion: Int = 1
    var imdbIsEstimated: Bool = false
    var endYear: Int? = nil
    var numberOfSeasons: Int = 0
    var numberOfEpisodes: Int = 0
    var seriesStatus: String = ""
    var creatorsData: Data = Data()
    var seasonsData: Data = Data()
    var watchedSeasonsData: Data = Data()
    /// "|Action|Drama|" – allows filtering without JSON decoding
    var genreKey: String = ""
    /// "|Netflix|Disney+|" – streaming (flatrate) providers only
    var providerKey: String = ""
    var trailerKey: String? = nil
    var isIndexing: Bool = false
    var lastIndexedAt: Date? = nil

    init(
        id: UUID = UUID(),
        mediaType: MediaType = .movie,
        tmdbID: Int? = nil,
        imdbID: String? = nil,
        title: String,
        originalTitle: String = "",
        releaseYear: Int,
        runtimeMinutes: Int = 0,
        overview: String = "",
        posterURL: String = "",
        backdropURL: String = "",
        director: String = "",
        imdbRating: Double? = nil,
        imdbIsEstimated: Bool = false,
        tmdbRatingPercent: Int? = nil,
        genres: [String] = [],
        cast: [String] = [],
        streamingProviders: [StreamingProvider] = [],
        magnetLinks: [MagnetLinkItem] = [],
        isWatchlist: Bool = true,
        isWatched: Bool = false,
        watchedDate: Date? = nil,
        userRating: Double? = nil,
        userComment: String = "",
        isFavorite: Bool = false,
        addedAt: Date = .now
    ) {
        self.id = id
        self.tmdbID = tmdbID
        self.imdbID = imdbID
        self.title = title
        self.originalTitle = originalTitle.isEmpty ? title : originalTitle
        self.releaseYear = releaseYear
        self.runtimeMinutes = runtimeMinutes
        self.overview = overview
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.director = director
        self.imdbRating = imdbRating
        self.tmdbRatingPercent = tmdbRatingPercent
        self.isWatchlist = isWatchlist
        self.isWatched = isWatched
        self.watchedDate = isWatched ? (watchedDate ?? .now) : watchedDate
        self.isRewatch = false
        self.userRating = userRating.map { RatingFormatter.snap($0) }
        self.userComment = userComment
        self.isFavorite = isFavorite
        self.addedAt = addedAt

        let validMagnets = magnetLinks.filter { $0.isValidMagnet }
        let normalizedGenres = GenreCatalog.normalize(genres)
        let streamingNames = Movie.uniqueStreamingNames(streamingProviders)

        self.hasStreaming = !streamingNames.isEmpty
        self.hasMagnetLinks = !validMagnets.isEmpty

        let encoder = JSONEncoder()
        self.genresData = (try? encoder.encode(normalizedGenres)) ?? Data()
        self.castData = (try? encoder.encode(cast)) ?? Data()
        self.streamingProvidersData = (try? encoder.encode(streamingProviders)) ?? Data()
        self.magnetLinksData = (try? encoder.encode(validMagnets)) ?? Data()

        self.mediaTypeRaw = mediaType.rawValue
        self.ratingScaleVersion = 2
        self.imdbIsEstimated = imdbIsEstimated
        self.genreKey = Movie.makeKey(normalizedGenres)
        self.providerKey = Movie.makeKey(streamingNames)
    }
}

// MARK: - Keys & Helpers
extension Movie {
    static func makeKey(_ values: [String]) -> String {
        let clean = values.filter { !$0.isEmpty }
        guard !clean.isEmpty else { return "" }
        return "|" + clean.joined(separator: "|") + "|"
    }

    static func splitKey(_ key: String) -> [String] {
        key.split(separator: "|").map { String($0) }
    }

    static func uniqueStreamingNames(_ providers: [StreamingProvider]) -> [String] {
        var seen = Set<String>()
        var names: [String] = []
        for provider in providers where provider.isStreaming {
            if seen.insert(provider.name).inserted {
                names.append(provider.name)
            }
        }
        return names
    }

    static func libraryKey(type: MediaType, tmdbID: Int) -> String {
        "\(type.rawValue)-\(tmdbID)"
    }

    var libraryKey: String? {
        guard let tmdbID else { return nil }
        return Movie.libraryKey(type: mediaType, tmdbID: tmdbID)
    }
}

// MARK: - Computed Properties
extension Movie {
    var mediaType: MediaType {
        get { MediaType(rawValue: mediaTypeRaw) ?? .movie }
        set { mediaTypeRaw = newValue.rawValue }
    }

    var isSeries: Bool { mediaType == .tv }

    var genres: [String] {
        get {
            if !genreKey.isEmpty { return Movie.splitKey(genreKey) }
            return (try? JSONDecoder().decode([String].self, from: genresData)) ?? []
        }
        set {
            let normalized = GenreCatalog.normalize(newValue)
            genresData = (try? JSONEncoder().encode(normalized)) ?? Data()
            genreKey = Movie.makeKey(normalized)
        }
    }

    var cast: [String] {
        get { (try? JSONDecoder().decode([String].self, from: castData)) ?? [] }
        set { castData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var creators: [String] {
        get { (try? JSONDecoder().decode([String].self, from: creatorsData)) ?? [] }
        set { creatorsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var seasons: [SeasonInfo] {
        get { (try? JSONDecoder().decode([SeasonInfo].self, from: seasonsData)) ?? [] }
        set { seasonsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var watchedSeasons: Set<Int> {
        get { Set((try? JSONDecoder().decode([Int].self, from: watchedSeasonsData)) ?? []) }
        set { watchedSeasonsData = (try? JSONEncoder().encode(newValue.sorted())) ?? Data() }
    }

    var streamingProviders: [StreamingProvider] {
        get { (try? JSONDecoder().decode([StreamingProvider].self, from: streamingProvidersData)) ?? [] }
        set {
            let names = Movie.uniqueStreamingNames(newValue)
            hasStreaming = !names.isEmpty
            providerKey = Movie.makeKey(names)
            streamingProvidersData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    var magnetLinks: [MagnetLinkItem] {
        get { (try? JSONDecoder().decode([MagnetLinkItem].self, from: magnetLinksData)) ?? [] }
        set {
            let valid = newValue.filter { $0.isValidMagnet }
            hasMagnetLinks = !valid.isEmpty
            magnetLinksData = (try? JSONEncoder().encode(valid)) ?? Data()
        }
    }

    /// Streaming (flatrate) provider names – cheap, no JSON decoding.
    var streamingNames: [String] { Movie.splitKey(providerKey) }

    var primaryGenre: String {
        if let first = genres.first { return first }
        return mediaType.label
    }

    var yearText: String {
        guard releaseYear > 0 else { return "" }
        guard isSeries else { return "\(releaseYear)" }
        if let endYear, endYear > 0 {
            return endYear == releaseYear ? "\(releaseYear)" : "\(releaseYear)–\(endYear)"
        }
        return seriesStatus == "Laufend" ? "\(releaseYear)–" : "\(releaseYear)"
    }

    var formattedRuntime: String {
        guard runtimeMinutes > 0 else { return "" }
        if isSeries { return "Ø \(runtimeMinutes) Min." }
        return Movie.formatMinutes(runtimeMinutes)
    }

    static func formatMinutes(_ minutes: Int) -> String {
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 && mins > 0 { return "\(hours) Std. \(mins) Min." }
        if hours > 0 { return "\(hours) Std." }
        return "\(mins) Min."
    }

    var seriesSummary: String {
        var parts: [String] = []
        if numberOfSeasons > 0 {
            parts.append(numberOfSeasons == 1 ? "1 Staffel" : "\(numberOfSeasons) Staffeln")
        }
        if numberOfEpisodes > 0 {
            parts.append(numberOfEpisodes == 1 ? "1 Episode" : "\(numberOfEpisodes) Episoden")
        }
        return parts.joined(separator: " • ")
    }

    /// Movies: runtime. Series: runtime × episodes (used for sorting).
    var totalRuntimeMinutes: Int {
        guard isSeries else { return runtimeMinutes }
        return runtimeMinutes * max(numberOfEpisodes, 1)
    }

    /// Minutes actually watched (for profile statistics).
    var watchedMinutes: Int {
        if !isSeries { return isWatched ? runtimeMinutes : 0 }
        let perEpisode = runtimeMinutes > 0 ? runtimeMinutes : 45
        if isWatched {
            return perEpisode * max(numberOfEpisodes, 1)
        }
        let watched = watchedSeasons
        guard !watched.isEmpty else { return 0 }
        let episodes = seasons.filter { watched.contains($0.number) }.reduce(0) { $0 + $1.episodeCount }
        return perEpisode * episodes
    }

    /// 0...1 progress through regular seasons.
    var seasonProgress: Double {
        let regular = seasons.filter { $0.number > 0 }
        guard !regular.isEmpty else { return isWatched ? 1 : 0 }
        let watched = watchedSeasons
        let count = regular.filter { watched.contains($0.number) }.count
        return Double(count) / Double(regular.count)
    }
}
