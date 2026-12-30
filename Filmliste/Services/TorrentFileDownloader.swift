import Foundation

// MARK: - In-Memory Per-Item & Per-Episode Torrent Cache
@MainActor
final class TorrentCacheService {
    static let shared = TorrentCacheService()

    private struct CacheEntry {
        let items: [MagnetLinkItem]
        let fetchedAt: Date
        let fingerprint: String
    }

    private var entries: [String: CacheEntry] = [:]
    private let ttl: TimeInterval = 30 * 60 // 30 min session cache to avoid spamming addons

    private init() {}

    static func cacheKey(
        mediaType: MediaType,
        imdbID: String?,
        tmdbID: Int?,
        season: Int?,
        episode: Int?
    ) -> String {
        let idPart: String
        if let imdb = imdbID?.trimmingCharacters(in: .whitespacesAndNewlines), !imdb.isEmpty {
            idPart = imdb.lowercased()
        } else if let tmdbID, tmdbID > 0 {
            idPart = "tmdb-\(tmdbID)"
        } else {
            idPart = "unknown"
        }

        if mediaType == .tv {
            let s = max(1, season ?? 1)
            let e = max(1, episode ?? 1)
            return "tv|\(idPart)|S\(s)E\(e)"
        }
        return "movie|\(idPart)"
    }

    func cachedItems(for key: String, config: DualTorrentConfiguration) -> [MagnetLinkItem]? {
        guard let entry = entries[key],
              entry.fingerprint == config.cacheFingerprint,
              Date.now.timeIntervalSince(entry.fetchedAt) < ttl else {
            return nil
        }
        return entry.items
    }

    func store(_ items: [MagnetLinkItem], for key: String, config: DualTorrentConfiguration) {
        entries[key] = CacheEntry(items: items, fetchedAt: .now, fingerprint: config.cacheFingerprint)
    }

    func invalidateAll() {
        entries.removeAll()
    }
}

// MARK: - .torrent File Downloader (Direct Torznab URL -> iTorrents -> Torcache)
enum TorrentDownloadError: LocalizedError {
    case unavailableInCache

    var errorDescription: String? {
        "No cached .torrent file was found for this release."
    }
}

struct TorrentFileDownloader: Sendable {
    private static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    private var session: URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }

    func downloadTorrentFile(
        for item: MagnetLinkItem,
        torznabAPIKey: String = ""
    ) async throws -> URL {
        var candidates: [URL] = []

        // 1. Prefer direct .torrent download URL from Torznab when available
        if let direct = item.torrentDownloadURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !direct.isEmpty,
           let directURL = Self.appendAPIKeyIfNeeded(rawURL: direct, apiKey: torznabAPIKey) {
            candidates.append(directURL)
        }

        // 2. Fallback to public torrent caches using uppercase 40-char hex infoHash
        if let upperHash = item.infoHashHexUpper, upperHash.count == 40 {
            if let itorrents = URL(string: "https://itorrents.org/torrent/\(upperHash).torrent") {
                candidates.append(itorrents)
            }
            if let torcache = URL(string: "https://torcache.net/torrent/\(upperHash).torrent") {
                candidates.append(torcache)
            }
        }

        guard !candidates.isEmpty else {
            throw TorrentDownloadError.unavailableInCache
        }

        for url in candidates {
            if let data = await fetchValidTorrentData(from: url) {
                let fallbackHash = item.infoHashHexUpper ?? UUID().uuidString
                let filename = Self.sanitizeFilename(item.title, fallbackHash: fallbackHash)
                let dir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("FTWTorrents", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

                let destURL = dir.appendingPathComponent("\(filename).torrent")
                try data.write(to: destURL, options: .atomic)
                return destURL
            }
        }

        throw TorrentDownloadError.unavailableInCache
    }

    private func fetchValidTorrentData(from url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/x-bittorrent, application/octet-stream;q=0.9, */*;q=0.1", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  Self.isValidBencodedTorrent(data) else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }

    /// Rejects HTML error pages / JSON responses; accepts only genuine bencoded torrent dictionaries.
    static func isValidBencodedTorrent(_ data: Data) -> Bool {
        guard data.count >= 32, data.first == UInt8(ascii: "d") else {
            return false
        }
        let markers = ["4:info", "6:pieces", "8:announce", "4:name"]
        for marker in markers {
            if data.range(of: Data(marker.utf8)) != nil {
                return true
            }
        }
        return false
    }

    static func sanitizeFilename(_ rawTitle: String, fallbackHash: String) -> String {
        let disallowed = CharacterSet(charactersIn: "/\\:?%*|\"<>!\n\r\t")
        let replaced = rawTitle
            .components(separatedBy: disallowed)
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: ".", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))

        let truncated = String(replaced.prefix(96)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if truncated.count >= 3 {
            return truncated
        }
        return "FTW-\(fallbackHash.prefix(12))"
    }

    private static func appendAPIKeyIfNeeded(rawURL: String, apiKey: String) -> URL? {
        guard var components = URLComponents(string: rawURL) else { return nil }
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanKey.isEmpty {
            var items = components.queryItems ?? []
            if !items.contains(where: { $0.name.lowercased() == "apikey" }) {
                items.append(URLQueryItem(name: "apikey", value: cleanKey))
                components.queryItems = items
            }
        }
        return components.url
    }
}
