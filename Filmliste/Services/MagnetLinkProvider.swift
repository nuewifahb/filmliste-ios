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
    var episodeNumber: Int? = nil

    init(
        mediaType: MediaType = .movie,
        title: String,
        originalTitle: String,
        releaseYear: Int,
        imdbID: String? = nil,
        tmdbID: Int? = nil,
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil
    ) {
        self.mediaType = mediaType
        self.title = title
        self.originalTitle = originalTitle.isEmpty ? title : originalTitle
        self.releaseYear = releaseYear
        self.imdbID = imdbID
        self.tmdbID = tmdbID
        self.seasonNumber = seasonNumber
        self.episodeNumber = episodeNumber
    }
}

// MARK: - Pre-Parsed Row Wrapper (Avoids Repeated Regex Evaluation During Rendering/Sorting)
struct ParsedMagnetRow: Identifiable, Sendable {
    let item: MagnetLinkItem
    let specs: ReleaseSpecs

    var id: String { item.id }
}

// MARK: - Magnet Sort Option
enum MagnetSortOption: String, CaseIterable, Identifiable, Sendable {
    case defaultOrder
    case bestQuality
    case mostSeeders
    case smallestSize

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        switch self {
        case .defaultOrder: return L10n.magnetSortDefault
        case .bestQuality: return L10n.magnetSortBest
        case .mostSeeders: return L10n.magnetSortSeeders
        case .smallestSize: return L10n.magnetSortSize
        }
    }

    var symbol: String {
        switch self {
        case .defaultOrder: return "list.number"
        case .bestQuality: return "sparkles"
        case .mostSeeders: return "arrow.up.circle"
        case .smallestSize: return "internaldrive"
        }
    }

    /// Quality score that heavily penalizes dead (0 seeder) releases so live torrents always rank first.
    static func effectiveQualityScore(for item: MagnetLinkItem, specs: ReleaseSpecs? = nil) -> Int {
        let resolvedSpecs = specs ?? ReleaseNameParser.parse(item.metadataParseInput)
        var score = resolvedSpecs.qualityScore
        if let seeders = item.seeders {
            if seeders == 0 {
                score -= 10_000
            } else if seeders < 3 {
                score -= 100
            } else {
                score += min(55, Int(log2(Double(seeders + 1)) * 7.0))
            }
        }
        return score
    }

    func sort(_ items: [MagnetLinkItem]) -> [MagnetLinkItem] {
        switch self {
        case .defaultOrder:
            return items
        case .bestQuality, .mostSeeders, .smallestSize:
            let rows = items.map { ParsedMagnetRow(item: $0, specs: ReleaseNameParser.parse($0.metadataParseInput)) }
            return sortParsed(rows).map { $0.item }
        }
    }

    func sortParsed(_ rows: [ParsedMagnetRow]) -> [ParsedMagnetRow] {
        switch self {
        case .defaultOrder:
            return rows
        case .bestQuality:
            return rows.sorted { lhs, rhs in
                let lScore = Self.effectiveQualityScore(for: lhs.item, specs: lhs.specs)
                let rScore = Self.effectiveQualityScore(for: rhs.item, specs: rhs.specs)
                if lScore != rScore { return lScore > rScore }
                let lSeed = lhs.item.seeders ?? -1
                let rSeed = rhs.item.seeders ?? -1
                if lSeed != rSeed { return lSeed > rSeed }
                return lhs.item.resolvedSizeBytes > rhs.item.resolvedSizeBytes
            }
        case .mostSeeders:
            return rows.sorted { lhs, rhs in
                let lSeed = lhs.item.seeders ?? -1
                let rSeed = rhs.item.seeders ?? -1
                if lSeed != rSeed { return lSeed > rSeed }
                return lhs.specs.qualityScore > rhs.specs.qualityScore
            }
        case .smallestSize:
            return rows.sorted { lhs, rhs in
                let lZero = (lhs.item.seeders == 0)
                let rZero = (rhs.item.seeders == 0)
                if lZero != rZero { return !lZero }
                let lBytes = lhs.item.resolvedSizeBytes
                let rBytes = rhs.item.resolvedSizeBytes
                if lBytes == 0 && rBytes > 0 { return false }
                if rBytes == 0 && lBytes > 0 { return true }
                if lBytes != rBytes { return lBytes < rBytes }
                return (lhs.item.seeders ?? 0) > (rhs.item.seeders ?? 0)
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
        let isEN = UserDefaults.standard.string(forKey: "filmliste.appLanguage") == "en"
        switch self {
        case .invalidEndpointURL:
            return isEN
                ? "Invalid indexer URL in Settings."
                : "Ungültige Indexer-URL in den Einstellungen."
        case .badHTTPStatus(let status):
            return isEN
                ? "Torrent indexer returned HTTP \(status)."
                : "Torrent-Indexer antwortete mit HTTP \(status)."
        case .malformedPayload:
            return isEN
                ? "Could not read torrent indexer response."
                : "Antwort des Torrent-Indexers konnte nicht gelesen werden."
        }
    }
}
