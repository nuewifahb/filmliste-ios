import Foundation
import SwiftData

// MARK: - Streaming Provider Info
struct StreamingProvider: Codable, Hashable, Sendable, Identifiable {
    enum AvailabilityType: String, Codable, Hashable, Sendable {
        case flatrate = "Stream"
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

    init(
        id: String = UUID().uuidString,
        title: String,
        magnetURI: String,
        quality: String = "1080p",
        sizeFormatted: String = "",
        seeders: Int? = nil,
        sourceName: String = "Indexer"
    ) {
        self.id = id
        self.title = title
        self.magnetURI = magnetURI
        self.quality = quality
        self.sizeFormatted = sizeFormatted
        self.seeders = seeders
        self.sourceName = sourceName
    }

    var isValidMagnet: Bool {
        magnetURI.lowercased().hasPrefix("magnet:?xt=urn:btih:")
            || magnetURI.lowercased().hasPrefix("magnet:?")
    }
}

// MARK: - SwiftData Persistent Movie Entity
@Model
final class Movie {
    @Attribute(.unique) var id: UUID
    var tmdbID: Int?
    var imdbID: String?

    var title: String
    var originalTitle: String
    var releaseYear: Int
    var runtimeMinutes: Int
    var overview: String
    var posterURL: String
    var backdropURL: String
    var director: String

    /// IMDb 0.0 - 10.0 score (if available)
    var imdbRating: Double?
    /// TMDB percentage 0 - 100
    var tmdbRatingPercent: Int?
    /// Normalized 0.0 - 5.0 rating derived from IMDb/TMDB
    var communityFiveStarScore: Double

    // User List & Tracking State
    var isWatchlist: Bool
    var isWatched: Bool
    var watchedDate: Date?
    var isRewatch: Bool
    var userRating: Double?
    var userComment: String
    var isFavorite: Bool
    var addedAt: Date

    // Fast filter flags (avoids JSON decoding during grid filtering)
    var hasStreaming: Bool
    var hasMagnetLinks: Bool

    // JSON-encoded payloads for iOS 17+ SwiftData stability & speed
    var genresData: Data
    var castData: Data
    var streamingProvidersData: Data
    var magnetLinksData: Data

    init(
        id: UUID = UUID(),
        tmdbID: Int? = nil,
        imdbID: String? = nil,
        title: String,
        originalTitle: String = "",
        releaseYear: Int,
        runtimeMinutes: Int = 120,
        overview: String = "",
        posterURL: String = "",
        backdropURL: String = "",
        director: String = "",
        imdbRating: Double? = nil,
        tmdbRatingPercent: Int? = nil,
        communityFiveStarScore: Double = 4.0,
        genres: [String] = [],
        cast: [String] = [],
        streamingProviders: [StreamingProvider] = [],
        magnetLinks: [MagnetLinkItem] = [],
        isWatchlist: Bool = true,
        isWatched: Bool = false,
        watchedDate: Date? = nil,
        isRewatch: Bool = false,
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
        self.communityFiveStarScore = communityFiveStarScore
        self.isWatchlist = isWatchlist
        self.isWatched = isWatched
        self.watchedDate = isWatched ? (watchedDate ?? .now) : watchedDate
        self.isRewatch = isRewatch
        self.userRating = userRating
        self.userComment = userComment
        self.isFavorite = isFavorite
        self.addedAt = addedAt

        let validMagnets = magnetLinks.filter(\.isValidMagnet)
        self.hasStreaming = !streamingProviders.isEmpty
        self.hasMagnetLinks = !validMagnets.isEmpty

        let encoder = JSONEncoder()
        self.genresData = (try? encoder.encode(genres)) ?? Data()
        self.castData = (try? encoder.encode(cast)) ?? Data()
        self.streamingProvidersData = (try? encoder.encode(streamingProviders)) ?? Data()
        self.magnetLinksData = (try? encoder.encode(validMagnets)) ?? Data()
    }
}

// MARK: - Computed Properties & Formatting
extension Movie {
    var genres: [String] {
        get { (try? JSONDecoder().decode([String].self, from: genresData)) ?? [] }
        set { genresData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var cast: [String] {
        get { (try? JSONDecoder().decode([String].self, from: castData)) ?? [] }
        set { castData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var streamingProviders: [StreamingProvider] {
        get { (try? JSONDecoder().decode([StreamingProvider].self, from: streamingProvidersData)) ?? [] }
        set {
            hasStreaming = !newValue.isEmpty
            streamingProvidersData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    var magnetLinks: [MagnetLinkItem] {
        get { (try? JSONDecoder().decode([MagnetLinkItem].self, from: magnetLinksData)) ?? [] }
        set {
            let valid = newValue.filter(\.isValidMagnet)
            hasMagnetLinks = !valid.isEmpty
            magnetLinksData = (try? JSONEncoder().encode(valid)) ?? Data()
        }
    }

    var displayScore: Double {
        if let userRating, userRating > 0 {
            return userRating
        }
        return communityFiveStarScore
    }

    var primaryGenre: String {
        genres.first ?? "Film"
    }

    var formattedRuntime: String {
        guard runtimeMinutes > 0 else { return "" }
        let hours = runtimeMinutes / 60
        let mins = runtimeMinutes % 60
        if hours > 0 && mins > 0 {
            return "\(hours)h \(mins)m"
        } else if hours > 0 {
            return "\(hours)h"
        } else {
            return "\(mins)m"
        }
    }

    var formattedScoreText: String {
        String(format: "%.1f", displayScore)
    }

    var formattedUserRatingCompact: String {
        guard let rating = userRating else {
            return String(format: "%.1f", communityFiveStarScore)
        }
        if rating.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", rating)
        }
        return String(format: "%.1f", rating)
    }
}
