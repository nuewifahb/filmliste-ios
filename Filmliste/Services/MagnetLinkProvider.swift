import Foundation

struct MagnetSearchQuery: Hashable, Sendable {
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var imdbID: String?
    var tmdbID: Int?
}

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
