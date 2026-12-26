import Foundation

// MARK: - Magnet Search Query (Movies & TV Series)
struct MagnetSearchQuery: Hashable, Sendable {
    var mediaType: MediaType
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var imdbID: String?
    var tmdbID: Int?
    var seasonNumber: Int? = nil

    init(
        mediaType: MediaType = .movie,
        title: String,
        originalTitle: String,
        releaseYear: Int,
        imdbID: String? = nil,
        tmdbID: Int? = nil,
        seasonNumber: Int? = nil
    ) {
        self.mediaType = mediaType
        self.title = title
        self.originalTitle = originalTitle.isEmpty ? title : originalTitle
        self.releaseYear = releaseYear
        self.imdbID = imdbID
        self.tmdbID = tmdbID
        self.seasonNumber = seasonNumber
    }
}

// MARK: - Magnet Sort Option
enum MagnetSortOption: String, CaseIterable, Identifiable, Sendable {
    case bestQuality = "Beste Qualität"
    case mostSeeders = "Meiste Seeder"
    case smallestSize = "Kleinste Grösse"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .bestQuality: return "sparkles"
        case .mostSeeders: return "arrow.up.circle"
        case .smallestSize: return "internaldrive"
        }
    }

    func sort(_ items: [MagnetLinkItem]) -> [MagnetLinkItem] {
        switch self {
        case .bestQuality:
            return items.sorted { lhs, rhs in
                let lScore = ReleaseNameParser.parse(lhs.title).qualityScore
                let rScore = ReleaseNameParser.parse(rhs.title).qualityScore
                if lScore != rScore { return lScore > rScore }
                let lSeed = lhs.seeders ?? -1
                let rSeed = rhs.seeders ?? -1
                if lSeed != rSeed { return lSeed > rSeed }
                return lhs.resolvedSizeBytes > rhs.resolvedSizeBytes
            }
        case .mostSeeders:
            return items.sorted { lhs, rhs in
                let lSeed = lhs.seeders ?? -1
                let rSeed = rhs.seeders ?? -1
                if lSeed != rSeed { return lSeed > rSeed }
                let lScore = ReleaseNameParser.parse(lhs.title).qualityScore
                let rScore = ReleaseNameParser.parse(rhs.title).qualityScore
                return lScore > rScore
            }
        case .smallestSize:
            return items.sorted { lhs, rhs in
                let lBytes = lhs.resolvedSizeBytes
                let rBytes = rhs.resolvedSizeBytes
                if lBytes == 0 && rBytes > 0 { return false }
                if rBytes == 0 && lBytes > 0 { return true }
                if lBytes != rBytes { return lBytes < rBytes }
                return (lhs.seeders ?? 0) > (rhs.seeders ?? 0)
            }
        }
    }
}

// MARK: - Magnet Provider Protocol & Errors
/// Modular interface for configurable Magnet-Link discovery (strictly Magnet-URIs only)
protocol MagnetLinkProvider: Sendable {
    func searchMagnets(
        for query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem]
}

enum MagnetProviderError: LocalizedError {
    case invalidEndpointURL
    case badHTTPStatus(Int)
    case malformedPayload

    var errorDescription: String? {
        switch self {
        case .invalidEndpointURL:
            return "Ungültige Indexer-URL in den Einstellungen."
        case .badHTTPStatus(let status):
            return "Magnet-Indexer antwortete mit HTTP \(status)."
        case .malformedPayload:
            return "Antwort des Magnet-Indexers konnte nicht gelesen werden."
        }
    }
}
