import Foundation

// MARK: - Stremio Manifest DTO
struct StremioManifestDTO: Decodable, Sendable {
    let id: String?
    let name: String
    let version: String?
    let description: String?
}

// MARK: - Stremio Stream Response DTOs
private struct StremioStreamResponseDTO: Decodable {
    let streams: [StremioStreamDTO]?
}

private struct StremioStreamDTO: Decodable {
    let name: String?
    let title: String?
    let description: String?
    let infoHash: String?
    let fileIdx: Int?
    let url: String?
    let magnet: String?
    let sources: [String]?
    let behaviorHints: StremioBehaviorHintsDTO?
}

private struct StremioBehaviorHintsDTO: Decodable {
    let filename: String?
    let videoSize: Int64?
    let bingeGroup: String?
}

// MARK: - Stremio Addon Errors
enum StremioAddonError: LocalizedError {
    case invalidAddonURL
    case missingIMDbID
    case badHTTPStatus(Int)
    case malformedPayload

    var errorDescription: String? {
        switch self {
        case .invalidAddonURL:
            return "Invalid Stremio addon URL."
        case .missingIMDbID:
            return "Missing IMDb ID (tt...) for Stremio addon lookup."
        case .badHTTPStatus(let code):
            return "Stremio addon returned HTTP \(code)."
        case .malformedPayload:
            return "Could not decode Stremio addon response."
        }
    }
}

// MARK: - Native Stremio Addon Protocol Client (Torrentio, Comet, MediaFusion, etc.)
struct StremioAddonService: Sendable {
    private static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    static let defaultPublicTrackers: [String] = [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://tracker.openbittorrent.com:6969/announce",
        "udp://exodus.desync.com:6969/announce"
    ]

    private var session: URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }

    // MARK: - Smart URL Normalization
    /// Converts `stremio://` -> `https://`, ensures scheme, strips `/manifest.json`, `/configure`, query/fragment on manifest, and trailing slashes.
    static func normalizeAddonBaseURL(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }

        if cleaned.lowercased().hasPrefix("stremio://") {
            cleaned = "https://" + cleaned.dropFirst("stremio://".count)
        } else if !cleaned.lowercased().hasPrefix("https://") && !cleaned.lowercased().hasPrefix("http://") {
            cleaned = "https://" + cleaned
        }

        // Remove fragment
        if let hashIdx = cleaned.firstIndex(of: "#") {
            cleaned = String(cleaned[..<hashIdx])
        }

        // Strip trailing query string if attached to manifest.json
        if let qIdx = cleaned.firstIndex(of: "?") {
            let beforeQ = String(cleaned[..<qIdx])
            if beforeQ.lowercased().hasSuffix("/manifest.json") || beforeQ.lowercased().hasSuffix("/configure") {
                cleaned = beforeQ
            }
        }

        // Trim trailing slashes repeatedly
        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }

        if cleaned.lowercased().hasSuffix("/manifest.json") {
            cleaned = String(cleaned.dropLast("/manifest.json".count))
        }
        if cleaned.lowercased().hasSuffix("/configure") {
            cleaned = String(cleaned.dropLast("/configure".count))
        }

        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }

        return cleaned
    }

    /// Encodes raw `|` and spaces in configured Torrentio filter segments so Foundation's `URL(string:)` succeeds reliably.
    static func makeEndpointURL(baseURL: String, suffixPath: String) -> URL? {
        let normalized = normalizeAddonBaseURL(baseURL)
        guard !normalized.isEmpty else { return nil }

        let safeBase = normalized
            .replacingOccurrences(of: "|", with: "%7C")
            .replacingOccurrences(of: " ", with: "%20")
        let cleanSuffix = suffixPath.hasPrefix("/") ? suffixPath : "/\(suffixPath)"
        return URL(string: safeBase + cleanSuffix)
    }

    // MARK: - Test Addon Manifest
    func testManifest(addonURL: String) async throws -> StremioManifestDTO {
        guard let url = Self.makeEndpointURL(baseURL: addonURL, suffixPath: "/manifest.json") else {
            throw StremioAddonError.invalidAddonURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw StremioAddonError.badHTTPStatus(http.statusCode)
        }

        do {
            return try JSONDecoder().decode(StremioManifestDTO.self, from: data)
        } catch {
            throw StremioAddonError.malformedPayload
        }
    }

    // MARK: - Fetch Streams (Movies & TV Episodes)
    func fetchStreams(
        imdbID: String,
        mediaType: MediaType,
        season: Int? = nil,
        episode: Int? = nil,
        addonURL: String,
        addonLabelFallback: String = "Torrentio",
        maxResults: Int = 30
    ) async throws -> [MagnetLinkItem] {
        let cleanIMDb = imdbID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIMDb.lowercased().hasPrefix("tt") else {
            throw StremioAddonError.missingIMDbID
        }

        let suffixPath: String
        let episodeTag: String?
        switch mediaType {
        case .movie:
            suffixPath = "/stream/movie/\(cleanIMDb).json"
            episodeTag = nil
        case .tv:
            let s = max(1, season ?? 1)
            let e = max(1, episode ?? 1)
            suffixPath = "/stream/series/\(cleanIMDb):\(s):\(e).json"
            episodeTag = String(format: "S%02dE%02d", s, e)
        }

        guard let url = Self.makeEndpointURL(baseURL: addonURL, suffixPath: suffixPath) else {
            throw StremioAddonError.invalidAddonURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw StremioAddonError.badHTTPStatus(http.statusCode)
        }

        let decoded: StremioStreamResponseDTO
        do {
            decoded = try JSONDecoder().decode(StremioStreamResponseDTO.self, from: data)
        } catch {
            throw StremioAddonError.malformedPayload
        }

        let streams = decoded.streams ?? []
        var items: [MagnetLinkItem] = []

        for stream in streams {
            guard let infoHash = Self.extractInfoHash(from: stream) else {
                continue
            }

            let detailText = [stream.title, stream.description]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")

            let releaseTitle = Self.extractReleaseTitle(
                filenameHint: stream.behaviorHints?.filename,
                detailText: detailText,
                fallbackName: stream.name
            )

            let seeders = Self.parseSeeders(in: detailText)
            let sizeInfo = Self.parseSize(
                detailText: detailText,
                videoSizeBytes: stream.behaviorHints?.videoSize
            )
            let providerName = Self.parseProvider(in: detailText)
            let originName = Self.parseOriginName(
                streamName: stream.name,
                fallback: addonLabelFallback
            )

            let sourceLabel: String
            if let providerName, !providerName.isEmpty,
               providerName.caseInsensitiveCompare(originName) != .orderedSame {
                sourceLabel = "\(originName) • \(providerName)"
            } else {
                sourceLabel = originName
            }

            let trackers = Self.extractTrackers(from: stream.sources)
            let magnetURI = MagnetURIBuilder.buildMagnetURI(
                infoHash: infoHash,
                displayName: releaseTitle,
                trackers: trackers
            )

            let rawMeta = [stream.name, detailText, stream.behaviorHints?.filename]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")

            let quality = ReleaseNameParser.parse(rawMeta).resolution ?? "HD"

            items.append(
                MagnetLinkItem(
                    id: "\(infoHash.lowercased())-\(episodeTag ?? "m")",
                    title: releaseTitle,
                    magnetURI: magnetURI,
                    quality: quality,
                    sizeFormatted: sizeInfo.formatted,
                    seeders: seeders,
                    sourceName: sourceLabel,
                    peers: nil,
                    sizeBytes: sizeInfo.bytes > 0 ? sizeInfo.bytes : nil,
                    addedManually: false,
                    torrentDownloadURL: nil,
                    providerOrigin: originName,
                    fileIdx: stream.fileIdx,
                    episodeTag: episodeTag,
                    rawMetadataText: rawMeta
                )
            )
        }

        let sorted = MagnetSortOption.bestQuality.sort(items)
        return Array(sorted.prefix(max(1, maxResults)))
    }

    // MARK: - Field Extraction Helpers
    private static func extractInfoHash(from stream: StremioStreamDTO) -> String? {
        if let hash = stream.infoHash?.trimmingCharacters(in: .whitespacesAndNewlines),
           MagnetURIBuilder.isValidInfoHash(hash) {
            return hash.lowercased()
        }

        if let magnet = stream.magnet?.trimmingCharacters(in: .whitespacesAndNewlines),
           let range = magnet.lowercased().range(of: "urn:btih:") {
            let tail = magnet[range.upperBound...]
            let candidate = String(tail.prefix { $0.isLetter || $0.isNumber })
            if MagnetURIBuilder.isValidInfoHash(candidate) {
                return candidate.lowercased()
            }
        }

        // Some Torrentio Real-Debrid/proxy streams expose the 40-char hex hash inside stream.url
        if let urlStr = stream.url,
           let hash = firstRegexGroup(pattern: #"/([A-Fa-f0-9]{40})(?:/|$|\?)"#, in: urlStr),
           MagnetURIBuilder.isValidInfoHash(hash) {
            return hash.lowercased()
        }

        return nil
    }

    private static func extractReleaseTitle(
        filenameHint: String?,
        detailText: String,
        fallbackName: String?
    ) -> String {
        if let hint = filenameHint?.trimmingCharacters(in: .whitespacesAndNewlines), !hint.isEmpty {
            return hint.replacingOccurrences(of: "\n", with: " ")
        }

        let lines = detailText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Collect title lines before the emoji metadata row
        let metadataMarkers = ["👤", "💾", "⚙️", "⚙", "🌱", "📦", "👥"]
        var titleLines: [String] = []
        for line in lines {
            if metadataMarkers.contains(where: { line.contains($0) }) {
                break
            }
            // Skip standalone short flag-only lines when we already have a release title
            if !titleLines.isEmpty && line.count <= 12 && !line.contains(".") {
                continue
            }
            titleLines.append(line)
        }

        if let best = titleLines.first(where: {
            let lower = $0.lowercased()
            return lower.contains("2160p") || lower.contains("1080p") || lower.contains("720p")
                || lower.contains("bluray") || lower.contains("web-dl") || lower.contains("webrip")
                || lower.contains("remux") || lower.contains("x265") || lower.contains("x264")
        }) {
            return best
        }

        if let first = titleLines.first, !first.isEmpty {
            return first
        }

        if let fallback = fallbackName?.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines),
           !fallback.isEmpty {
            return fallback
        }

        return "Release"
    }

    private static func parseSeeders(in text: String) -> Int? {
        guard let raw = firstRegexGroup(pattern: #"(?:👤|🌱|👥)\s*([0-9][0-9.,]*)"#, in: text) else {
            return nil
        }
        let digitsOnly = raw.filter { $0.isNumber }
        return Int(digitsOnly)
    }

    private static func parseSize(detailText: String, videoSizeBytes: Int64?) -> (formatted: String, bytes: Int64) {
        if let rawSize = firstRegexGroup(
            pattern: #"(?:💾|📦)\s*([0-9]+(?:[.,][0-9]+)?\s*(?:TB|TiB|GB|GiB|MB|MiB|KB|KiB))"#,
            in: detailText
        ) {
            let normalized = rawSize.replacingOccurrences(of: ",", with: ".")
            let parsedBytes = MagnetURIBuilder.parseSize(normalized)
            if parsedBytes > 0 {
                return (MagnetURIBuilder.formatBytes(parsedBytes), parsedBytes)
            }
            return (normalized, 0)
        }

        if let videoSizeBytes, videoSizeBytes > 0 {
            return (MagnetURIBuilder.formatBytes(videoSizeBytes), videoSizeBytes)
        }

        // Unmarked fallback size regex (e.g. "24.2 GB")
        if let plain = firstRegexGroup(
            pattern: #"\b([0-9]+(?:\.[0-9]+)?\s*(?:TB|TiB|GB|GiB|MB|MiB))\b"#,
            in: detailText
        ) {
            let parsedBytes = MagnetURIBuilder.parseSize(plain)
            if parsedBytes > 0 {
                return (MagnetURIBuilder.formatBytes(parsedBytes), parsedBytes)
            }
        }

        return ("", 0)
    }

    private static func parseProvider(in text: String) -> String? {
        guard let raw = firstRegexGroup(
            pattern: #"(?:⚙️|⚙|🔗|🔎)\s*([^\n👤💾📦⚙️⚙🔗🔎|]+)"#,
            in: text
        ) else {
            return nil
        }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func parseOriginName(streamName: String?, fallback: String) -> String {
        guard let streamName else { return fallback }
        let firstLine = streamName
            .components(separatedBy: .newlines)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !firstLine.isEmpty else { return fallback }

        let stripped = firstLine
            .replacingOccurrences(of: #"\s*\[[^\]]*\]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\b(4k|2160p|1080p|720p|480p|uhd|hdr|dv|sd)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-•|+")))

        return stripped.isEmpty ? fallback : stripped
    }

    private static func extractTrackers(from sources: [String]?) -> [String] {
        var seen = Set<String>()
        var trackers: [String] = []

        func appendUnique(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let lower = trimmed.lowercased()
            guard lower.hasPrefix("udp://") || lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("wss://") else {
                return
            }
            if seen.insert(lower).inserted {
                trackers.append(trimmed)
            }
        }

        for entry in sources ?? [] {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasPrefix("tracker:") {
                let stripped = String(trimmed.dropFirst("tracker:".count))
                appendUnique(stripped)
            } else {
                appendUnique(trimmed)
            }
        }

        for fallback in defaultPublicTrackers {
            appendUnique(fallback)
        }

        return trackers
    }

    private static func firstRegexGroup(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let swiftRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }
}
