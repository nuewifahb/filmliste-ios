import Foundation
import SwiftData

// MARK: - Media Type
enum MediaType: String, Codable, CaseIterable, Identifiable, Sendable {
    case movie
    case tv

    var id: String { rawValue }
    @MainActor var localizedLabel: String { self == .movie ? L10n.movie : L10n.seriesSingular }
    @MainActor var localizedPluralLabel: String { self == .movie ? L10n.moviesWord : L10n.seriesPlural }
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
    var peers: Int?
    var sizeBytes: Int64?
    var addedManually: Bool?
    // v2.1 backward-compatible optional fields
    var torrentDownloadURL: String?
    var providerOrigin: String?
    var fileIdx: Int?
    var episodeTag: String?
    var rawMetadataText: String?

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
        addedManually: Bool? = nil,
        torrentDownloadURL: String? = nil,
        providerOrigin: String? = nil,
        fileIdx: Int? = nil,
        episodeTag: String? = nil,
        rawMetadataText: String? = nil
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
        self.torrentDownloadURL = torrentDownloadURL
        self.providerOrigin = providerOrigin
        self.fileIdx = fileIdx
        self.episodeTag = episodeTag
        self.rawMetadataText = rawMetadataText
    }

    var isValidMagnet: Bool {
        magnetURI.lowercased().hasPrefix("magnet:?")
    }

    var infoHash: String? {
        let lower = magnetURI.lowercased()
        guard let range = lower.range(of: "urn:btih:") else { return nil }
        let tail = lower[range.upperBound...]
        let hash = tail.prefix { $0.isLetter || $0.isNumber }
        return hash.isEmpty ? nil : String(hash)
    }

    /// Returns a 40-character uppercase hex SHA-1 infoHash (decoding 32-char Base32 hashes when needed).
    var infoHashHexUpper: String? {
        guard let raw = infoHash else { return nil }
        if raw.count == 40 && raw.allSatisfy({ $0.isHexDigit }) {
            return raw.uppercased()
        }
        if raw.count == 32, let decoded = Self.base32Decode(raw.uppercased()), decoded.count == 20 {
            return decoded.map { String(format: "%02X", $0) }.joined()
        }
        return nil
    }

    var metadataParseInput: String {
        if let raw = rawMetadataText, !raw.isEmpty {
            return "\(raw) \(title)"
        }
        return title
    }

    var displaySourceBadge: String {
        let cleanSource = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSource.isEmpty { return cleanSource }
        if let origin = providerOrigin, !origin.isEmpty { return origin }
        return "Indexer"
    }

    var resolvedSizeBytes: Int64 {
        if let sizeBytes, sizeBytes > 0 { return sizeBytes }
        return MagnetURIBuilder.parseSize(sizeFormatted)
    }

    private static func base32Decode(_ input: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var lookup: [Character: UInt8] = [:]
        for (idx, ch) in alphabet.enumerated() {
            lookup[ch] = UInt8(idx)
        }

        var buffer: UInt32 = 0
        var bitsLeft = 0
        var output = Data()

        for ch in input {
            guard let val = lookup[ch] else { return nil }
            buffer = (buffer << 5) | UInt32(val)
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                output.append(UInt8((buffer >> bitsLeft) & 0xFF))
            }
        }
        return output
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
/// Keeps original class name `Movie` for automatic lightweight migration across app updates.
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

    /// Verified IMDb 0.0 - 10.0 score (ONLY genuine OMDb/IMDb scores when `imdbIsEstimated == false`).
    var imdbRating: Double?
    /// TMDB percentage 0 - 100
    var tmdbRatingPercent: Int?

    // User List & Tracking State
    var isWatchlist: Bool
    var isWatched: Bool
    /// Strictly optional so imported `[x]` entries without dates stay undated (`nil`).
    var watchedDate: Date?
    var isRewatch: Bool
    /// Personal rating 0.5 - 10.0 in 0.5 steps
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

    // MARK: v2 / v3 attributes (defaults enable automatic lightweight migration)
    var mediaTypeRaw: String = "movie"
    /// 1 = legacy 5-star scale, 2 = 1–10 scale
    var ratingScaleVersion: Int = 2
    /// Legacy flag from v2 when TMDB vote_average was stored in `imdbRating`.
    var imdbIsEstimated: Bool = false
    /// Dedicated TMDB 0.0 - 10.0 score (kept strictly separate from genuine IMDb scores).
    var tmdbRating: Double? = nil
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
        tmdbRating: Double? = nil,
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
        self.tmdbRating = tmdbRating
        self.tmdbRatingPercent = tmdbRatingPercent
        self.isWatchlist = isWatchlist
        self.isWatched = isWatched
        // Do NOT fabricate a watchedDate when caller explicitly passes nil (e.g. undated Markdown imports)
        self.watchedDate = watchedDate
        self.isRewatch = false
        self.userRating = userRating.map { RatingFormatter.snap($0) }
        self.userComment = userComment
        self.isFavorite = isFavorite
        self.addedAt = addedAt

        let validMagnets = magnetLinks.filter { $0.isValidMagnet }
        let normalizedGenres = GenreCatalog.disambiguateCompositeGenres(
            genres,
            title: title,
            originalTitle: originalTitle.isEmpty ? title : originalTitle,
            overview: overview
        )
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

    /// Genuine verified IMDb score only — never returns a disguised TMDB vote_average.
    var verifiedIMDbRating: Double? {
        guard !imdbIsEstimated, let score = imdbRating, score > 0 else { return nil }
        return score
    }

    /// Honest TMDB 0.0–10.0 score (falls back to legacy estimated field or percentage).
    var displayTMDBRating: Double? {
        if let tmdbRating, tmdbRating > 0 {
            return (tmdbRating * 10.0).rounded() / 10.0
        }
        if imdbIsEstimated, let legacyEst = imdbRating, legacyEst > 0 {
            return (legacyEst * 10.0).rounded() / 10.0
        }
        if let pct = tmdbRatingPercent, pct > 0 {
            return (Double(pct) / 10.0 * 10.0).rounded() / 10.0
        }
        return nil
    }

    var genres: [String] {
        get {
            if !genreKey.isEmpty { return Movie.splitKey(genreKey) }
            return (try? JSONDecoder().decode([String].self, from: genresData)) ?? []
        }
        set {
            let normalized = GenreCatalog.disambiguateCompositeGenres(
                newValue,
                title: title,
                originalTitle: originalTitle,
                overview: overview
            )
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

    var streamingNames: [String] { Movie.splitKey(providerKey) }

    var yearText: String {
        guard releaseYear > 0 else { return "" }
        guard isSeries else { return "\(releaseYear)" }
        if let endYear, endYear > 0 {
            return endYear == releaseYear ? "\(releaseYear)" : "\(releaseYear)–\(endYear)"
        }
        return seriesStatus == "Laufend" || seriesStatus == "Returning Series"
            ? "\(releaseYear)–"
            : "\(releaseYear)"
    }

    @MainActor
    var formattedRuntime: String {
        guard runtimeMinutes > 0 else { return "" }
        if isSeries { return L10n.episodeRuntime(minutes: runtimeMinutes) }
        return L10n.runtime(minutes: runtimeMinutes)
    }

    @MainActor
    var seriesSummary: String {
        var parts: [String] = []
        if numberOfSeasons > 0 {
            parts.append(L10n.seasons(numberOfSeasons))
        }
        if numberOfEpisodes > 0 {
            parts.append(L10n.episodes(numberOfEpisodes))
        }
        return parts.joined(separator: " • ")
    }

    var totalRuntimeMinutes: Int {
        guard isSeries else { return runtimeMinutes }
        let regularEpisodes = max(numberOfEpisodes, seasons.filter { $0.number > 0 }.reduce(0) { $0 + $1.episodeCount }, 1)
        let perEpisode = runtimeMinutes > 0 ? runtimeMinutes : 45
        return perEpisode * regularEpisodes
    }

    var seasonProgress: Double {
        let regular = seasons.filter { $0.number > 0 }
        guard !regular.isEmpty else { return isWatched ? 1 : 0 }
        let watched = watchedSeasons
        let count = regular.filter { watched.contains($0.number) }.count
        return Double(count) / Double(regular.count)
    }
}
