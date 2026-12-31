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
        let isEN = UserDefaults.standard.string(forKey: "filmliste.appLanguage") == "en"
        switch self {
        case .invalidAddonURL:
            return isEN
                ? "Invalid Stremio addon URL."
                : "Ungültige Stremio-Addon-URL."
        case .missingIMDbID:
            return isEN
                ? "Missing IMDb ID (tt…) for Stremio lookup."
                : "Keine IMDb-ID (tt…) für Stremio-Abfrage gefunden."
        case .badHTTPStatus(let code):
            return isEN
                ? "Stremio addon returned HTTP \(code)."
                : "Stremio-Addon antwortete mit HTTP \(code)."
        case .malformedPayload:
            return isEN
                ? "Could not decode Stremio addon response."
                : "Stremio-Addon-Antwort konnte nicht gelesen werden."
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

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }()

    private static let regexURLInfoHashPath = try! NSRegularExpression(
        pattern: #"/([A-Fa-f0-9]{40})(?:/|$|\?)"#,
        options: [.caseInsensitive]
    )
    private static let regexSeeders = try! NSRegularExpression(
        pattern: #"(?:👤|🌱|👥)\s*([0-9]+(?:[.,][0-9]+)?\s*[kKmM]?)"#,
        options: []
    )
    private static let regexEmojiSize = try! NSRegularExpression(
        pattern: #"(?:💾|📦)\s*([0-9]+(?:[.,][0-9]+)?\s*(?:TB|TiB|GB|GiB|MB|MiB|KB|KiB))"#,
        options: [.caseInsensitive]
    )
    private static let regexPlainSize = try! NSRegularExpression(
        pattern: #"\b([0-9]+(?:\.[0-9]+)?\s*(?:TB|TiB|GB|GiB|MB|MiB))\b"#,
        options: [.caseInsensitive]
    )
    private static let regexProvider = try! NSRegularExpression(
        pattern: #"(?:⚙️|⚙|🔗|🔎)\s*([^\n👤💾📦⚙️⚙🔗🔎|]+)"#,
        options: []
    )
    private static let regexShortEpisodeFilenameStub = try! NSRegularExpression(
        pattern: #"^(?:s\d{1,2}[._ -]?e\d{1,3}|e?\d{1,3}|ep(?:isode)?[._ -]*\d{1,3})$"#,
        options: [.caseInsensitive]
    )

    // MARK: - Smart URL Normalization
    /// Converts `stremio://` -> `https://`, ensures scheme, strips query/fragment, `/manifest.json`, `/configure`, and trailing slashes.
    static func normalizeAddonBaseURL(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }

        if cleaned.lowercased().hasPrefix("stremio://") {
            cleaned = "https://" + cleaned.dropFirst("stremio://".count)
        } else if !cleaned.lowercased().hasPrefix("https://") && !cleaned.lowercased().hasPrefix("http://") {
            cleaned = "https://" + cleaned
        }

        // Remove fragment and query string before appending Stremio paths
        if let hashIdx = cleaned.firstIndex(of: "#") {
            cleaned = String(cleaned[..<hashIdx])
        }
        if let qIdx = cleaned.firstIndex(of: "?") {
            cleaned = String(cleaned[..<qIdx])
        }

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

    /// Safely constructs a Stremio endpoint URL, percent-encoding `|`, `[`, `]`, spaces, and non-ASCII path characters without double-encoding `%XX`.
    static func makeEndpointURL(baseURL: String, suffixPath: String) -> URL? {
        let normalized = normalizeAddonBaseURL(baseURL)
        guard !normalized.isEmpty,
              let schemeRange = normalized.range(of: "://") else {
            return nil
        }

        let afterScheme = normalized[schemeRange.upperBound...]
        let authority: String
        let basePath: String
        if let slashIdx = afterScheme.firstIndex(of: "/") {
            authority = String(normalized[..<slashIdx])
            basePath = String(normalized[slashIdx...])
        } else {
            authority = normalized
            basePath = ""
        }

        let cleanSuffix = suffixPath.hasPrefix("/") ? suffixPath : "/\(suffixPath)"
        let encodedPath = percentEncodePathPreservingEscapes(basePath + cleanSuffix)
        return URL(string: authority + encodedPath)
    }

    private static func percentEncodePathPreservingEscapes(_ rawPath: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "|[]\"<>\\^`{}")

        let utf8 = Array(rawPath.utf8)
        var result = ""
        result.reserveCapacity(utf8.count + 16)

        var i = 0
        while i < utf8.count {
            let byte = utf8[i]
            // Preserve existing valid %XX escapes verbatim
            if byte == UInt8(ascii: "%"),
               i + 2 < utf8.count,
               isASCIIHex(utf8[i + 1]),
               isASCIIHex(utf8[i + 2]) {
                result.append("%")
                result.append(Character(UnicodeScalar(utf8[i + 1])))
                result.append(Character(UnicodeScalar(utf8[i + 2])))
                i += 3
                continue
            }

            if byte < 0x80 {
                let scalar = UnicodeScalar(byte)
                if allowed.contains(scalar) {
                    result.append(Character(scalar))
                } else {
                    result.append(String(format: "%%%02X", byte))
                }
            } else {
                result.append(String(format: "%%%02X", byte))
            }
            i += 1
        }
        return result
    }

    private static func isASCIIHex(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "F"))
            || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f"))
    }

    // MARK: - Test Addon Manifest
    func testManifest(addonURL: String) async throws -> StremioManifestDTO {
        guard let url = Self.makeEndpointURL(baseURL: addonURL, suffixPath: "/manifest.json") else {
            throw StremioAddonError.invalidAddonURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await Self.session.data(for: request)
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

        let (data, response) = try await Self.session.data(for: request)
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

            let detailText = Self.combineUniqueDetailText(title: stream.title, description: stream.description)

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

            let rawMeta = Self.buildRawMetadataText(
                streamName: stream.name,
                detailText: detailText,
                filenameHint: stream.behaviorHints?.filename
            )

            let quality = ReleaseNameParser.parse(rawMeta).resolution ?? "HD"
            let fileIdxSuffix = stream.fileIdx.map { "-\($0)" } ?? ""

            items.append(
                MagnetLinkItem(
                    id: "\(infoHash.lowercased())-\(episodeTag ?? "m")\(fileIdxSuffix)",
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

            // Slice in Stremio's native order for 1:1 parity with Stremio
            if items.count >= max(1, maxResults) {
                break
            }
        }

        return items
    }

    // MARK: - Field Extraction Helpers
    private static func combineUniqueDetailText(title: String?, description: String?) -> String {
        let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanDesc = description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if cleanTitle.isEmpty { return cleanDesc }
        if cleanDesc.isEmpty { return cleanTitle }
        if cleanTitle.caseInsensitiveCompare(cleanDesc) == .orderedSame {
            return cleanTitle
        }
        if cleanDesc.localizedCaseInsensitiveContains(cleanTitle) {
            return cleanDesc
        }
        if cleanTitle.localizedCaseInsensitiveContains(cleanDesc) {
            return cleanTitle
        }
        return "\(cleanTitle)\n\(cleanDesc)"
    }

    private static func buildRawMetadataText(
        streamName: String?,
        detailText: String,
        filenameHint: String?
    ) -> String {
        var parts: [String] = []
        if let name = streamName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            parts.append(name)
        }
        if !detailText.isEmpty {
            parts.append(detailText)
        }
        if let hint = filenameHint?.trimmingCharacters(in: .whitespacesAndNewlines),
           !hint.isEmpty,
           !detailText.localizedCaseInsensitiveContains(hint) {
            parts.append(hint)
        }
        return parts.joined(separator: "\n")
    }

    private static func extractInfoHash(from stream: StremioStreamDTO) -> String? {
        if let hash = stream.infoHash?.trimmingCharacters(in: .whitespacesAndNewlines),
           MagnetURIBuilder.isValidInfoHash(hash) {
            return hash.lowercased()
        }

        for uriCandidate in [stream.magnet, stream.url] {
            if let uri = uriCandidate?.trimmingCharacters(in: .whitespacesAndNewlines),
               let range = uri.lowercased().range(of: "urn:btih:") {
                let tail = uri[range.upperBound...]
                let candidate = String(tail.prefix { $0.isLetter || $0.isNumber })
                if MagnetURIBuilder.isValidInfoHash(candidate) {
                    return candidate.lowercased()
                }
            }
        }

        if let urlStr = stream.url,
           let hash = firstRegexGroup(of: regexURLInfoHashPath, in: urlStr),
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
        let lines = detailText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let metadataMarkers = ["👤", "💾", "⚙️", "⚙", "🌱", "📦", "👥"]
        var titleLines: [String] = []
        for line in lines {
            if metadataMarkers.contains(where: { line.contains($0) }) {
                break
            }
            if !titleLines.isEmpty && line.count <= 12 && !line.contains(".") {
                continue
            }
            titleLines.append(line)
        }

        let bestDetailLine: String? = titleLines.first(where: {
            let lower = $0.lowercased()
            return lower.contains("2160p") || lower.contains("1080p") || lower.contains("720p")
                || lower.contains("bluray") || lower.contains("web-dl") || lower.contains("webrip")
                || lower.contains("remux") || lower.contains("x265") || lower.contains("x264")
        }) ?? titleLines.first

        if let rawHint = filenameHint?.trimmingCharacters(in: .whitespacesAndNewlines), !rawHint.isEmpty {
            let cleanHint = (rawHint as NSString).lastPathComponent
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let stem = (cleanHint as NSString).deletingPathExtension
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let stemRange = NSRange(stem.startIndex..<stem.endIndex, in: stem)
            let isEpisodeStub = stem.count < 14
                || regexShortEpisodeFilenameStub.firstMatch(in: stem, options: [], range: stemRange) != nil

            // Do not prefer short season-pack episode stubs like "01.mkv" or "S01E01.mkv" when detailText has the full release title
            if isEpisodeStub, let detail = bestDetailLine, detail.count > cleanHint.count {
                return detail
            }
            if !cleanHint.isEmpty {
                return cleanHint
            }
        }

        if let bestDetailLine, !bestDetailLine.isEmpty {
            return bestDetailLine
        }

        if let fallback = fallbackName?.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines),
           !fallback.isEmpty {
            return fallback
        }

        return "Release"
    }

    private static func parseSeeders(in text: String) -> Int? {
        guard let raw = firstRegexGroup(of: regexSeeders, in: text) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lower = trimmed.lowercased()
        if lower.hasSuffix("k") || lower.hasSuffix("m") {
            let multiplier: Double = lower.hasSuffix("m") ? 1_000_000.0 : 1_000.0
            let numberPart = String(lower.dropLast())
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: ",", with: ".")
            if let value = Double(numberPart), value >= 0 {
                return Int((value * multiplier).rounded())
            }
        }

        let digitsOnly = trimmed.filter { $0.isNumber }
        return Int(digitsOnly)
    }

    private static func parseSize(detailText: String, videoSizeBytes: Int64?) -> (formatted: String, bytes: Int64) {
        if let rawSize = firstRegexGroup(of: regexEmojiSize, in: detailText) {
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

        if let plain = firstRegexGroup(of: regexPlainSize, in: detailText) {
            let parsedBytes = MagnetURIBuilder.parseSize(plain)
            if parsedBytes > 0 {
                return (MagnetURIBuilder.formatBytes(parsedBytes), parsedBytes)
            }
        }

        return ("", 0)
    }

    private static func parseProvider(in text: String) -> String? {
        guard let raw = firstRegexGroup(of: regexProvider, in: text) else {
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

    private static func firstRegexGroup(of regex: NSRegularExpression, in text: String) -> String? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              match.range(at: 1).location != NSNotFound,
              let swiftRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }
}
