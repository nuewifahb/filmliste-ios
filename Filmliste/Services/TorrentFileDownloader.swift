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

// MARK: - .torrent File Downloader (Host-Verified Torznab URL -> iTorrents -> BTCache)
enum TorrentDownloadError: LocalizedError {
    case unavailableInCache

    var errorDescription: String? {
        let isEN = UserDefaults.standard.string(forKey: "filmliste.appLanguage") == "en"
        return isEN
            ? "No cached .torrent file was found for this release."
            : "Keine .torrent-Datei im Cache für diesen Release gefunden."
    }
}

struct TorrentFileDownloader: Sendable {
    private static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }()

    func downloadTorrentFile(
        for item: MagnetLinkItem,
        torznabEndpointURL: String = "",
        torznabAPIKey: String = ""
    ) async throws -> URL {
        var candidates: [URL] = []

        // 1. Prefer direct .torrent download URL from Torznab (appending apikey ONLY when host matches configured Torznab server)
        if let direct = item.torrentDownloadURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           !direct.isEmpty,
           let directURL = Self.appendAPIKeyIfSameHost(
               rawURL: direct,
               torznabEndpointURL: torznabEndpointURL,
               apiKey: torznabAPIKey
           ) {
            candidates.append(directURL)
        }

        // 2. Fallback to public torrent caches using uppercase 40-char hex infoHash
        if let upperHash = item.infoHashHexUpper, upperHash.count == 40 {
            if let itorrents = URL(string: "https://itorrents.org/torrent/\(upperHash).torrent") {
                candidates.append(itorrents)
            }
            if let btcache = URL(string: "https://btcache.me/torrent/\(upperHash)") {
                candidates.append(btcache)
            }
        }

        guard !candidates.isEmpty else {
            throw TorrentDownloadError.unavailableInCache
        }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FTWTorrents", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        Self.pruneStaleTempFiles(in: dir, maxAge: 24 * 60 * 60)

        for url in candidates {
            if let data = await fetchValidTorrentData(from: url) {
                let fallbackHash = item.infoHashHexUpper ?? UUID().uuidString.replacingOccurrences(of: "-", with: "")
                let filename = Self.sanitizeFilename(item.title, fallbackHash: fallbackHash)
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
            let (data, response) = try await Self.session.data(for: request)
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

    /// Rejects HTML error pages / JSON responses; requires a genuine bencoded dictionary containing the mandatory `4:info` key.
    static func isValidBencodedTorrent(_ data: Data) -> Bool {
        guard data.count >= 32,
              data.first == UInt8(ascii: "d"),
              data.range(of: Data("4:info".utf8)) != nil else {
            return false
        }
        return true
    }

    /// Produces a clean, collision-free filename by appending an 8-character hash suffix.
    static func sanitizeFilename(_ rawTitle: String, fallbackHash: String) -> String {
        let disallowed = CharacterSet(charactersIn: "/\\:?%*|\"<>!\n\r\t")
        let replaced = rawTitle
            .components(separatedBy: disallowed)
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: ".", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))

        let shortHash = String(fallbackHash.prefix(8))
        let truncated = String(replaced.prefix(86)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if truncated.count >= 3 {
            return shortHash.isEmpty ? truncated : "\(truncated)-\(shortHash)"
        }
        return "FTW-\(fallbackHash.prefix(12))"
    }

    /// Appends `apikey` ONLY when `rawURL` shares the exact same host (and port, if configured) as the user's Torznab endpoint.
    static func appendAPIKeyIfSameHost(
        rawURL: String,
        torznabEndpointURL: String,
        apiKey: String
    ) -> URL? {
        guard var components = URLComponents(string: rawURL) else { return nil }
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEndpoint = torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines)

        if !cleanKey.isEmpty,
           !cleanEndpoint.isEmpty,
           let torznabComponents = URLComponents(string: cleanEndpoint),
           let targetHost = components.host?.lowercased(),
           let allowedHost = torznabComponents.host?.lowercased(),
           !allowedHost.isEmpty,
           targetHost == allowedHost,
           (torznabComponents.port == nil || components.port == torznabComponents.port) {
            var items = components.queryItems ?? []
            if !items.contains(where: { $0.name.lowercased() == "apikey" }) {
                items.append(URLQueryItem(name: "apikey", value: cleanKey))
                components.queryItems = items
            }
        }
        return components.url
    }

    private static func pruneStaleTempFiles(in directory: URL, maxAge: TimeInterval) {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let cutoff = Date.now.addingTimeInterval(-maxAge)
        for fileURL in urls {
            if let values = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey]),
               let timestamp = values.contentModificationDate ?? values.creationDate,
               timestamp < cutoff {
                try? fm.removeItem(at: fileURL)
            }
        }
    }
}
