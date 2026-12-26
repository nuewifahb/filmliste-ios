import Foundation

/// Configurable Magnet-Link Service supporting self-hosted Torznab (Prowlarr/Jackett) and Custom JSON endpoints.
/// Strictly returns `magnet:?xt=urn:btih:...` links only (never downloads .torrent files).
struct ConfigurableMagnetService: MagnetLinkProvider {
    private var session: URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        return URLSession(configuration: cfg)
    }

    func searchMagnets(
        for query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        guard config.isEnabled else { return [] }

        switch config.mode {
        case .disabled:
            return []
        case .torznab:
            return try await fetchTorznab(query: query, config: config)
        case .customJSON:
            return try await fetchCustomJSON(query: query, config: config)
        }
    }

    // MARK: - Torznab XML (Prowlarr / Jackett)
    private func fetchTorznab(
        query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        let cleanIMDb = query.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let baseTitle = query.originalTitle.isEmpty ? query.title : query.originalTitle

        switch query.mediaType {
        case .movie:
            if !cleanIMDb.isEmpty {
                let imdbResults = (try? await executeTorznabRequest(
                    params: [
                        URLQueryItem(name: "t", value: "movie"),
                        URLQueryItem(name: "imdbid", value: cleanIMDb)
                    ],
                    config: config
                )) ?? []
                if !imdbResults.isEmpty {
                    return Array(Self.deduplicateAndSort(imdbResults).prefix(config.maxResults))
                }
            }

            let searchTerm = query.releaseYear > 0
                ? "\(baseTitle) \(query.releaseYear)"
                : baseTitle
            let fallbackResults = try await executeTorznabRequest(
                params: [
                    URLQueryItem(name: "t", value: "search"),
                    URLQueryItem(name: "cat", value: "2000"),
                    URLQueryItem(name: "q", value: searchTerm)
                ],
                config: config
            )
            return Array(Self.deduplicateAndSort(fallbackResults).prefix(config.maxResults))

        case .tv:
            var combined: [MagnetLinkItem] = []

            if !cleanIMDb.isEmpty {
                var tvParams = [
                    URLQueryItem(name: "t", value: "tvsearch"),
                    URLQueryItem(name: "imdbid", value: cleanIMDb)
                ]
                if let season = query.seasonNumber, season > 0 {
                    tvParams.append(URLQueryItem(name: "season", value: "\(season)"))
                }
                if let imdbItems = try? await executeTorznabRequest(params: tvParams, config: config) {
                    combined.append(contentsOf: imdbItems)
                }
            }

            if combined.count < config.maxResults {
                let fallbackQueries: [String]
                if let season = query.seasonNumber, season > 0 {
                    let seasonTag = String(format: "S%02d", season)
                    fallbackQueries = ["\(baseTitle) \(seasonTag)"]
                } else {
                    fallbackQueries = [
                        "\(baseTitle) Complete",
                        "\(baseTitle) S01"
                    ]
                }

                var lastError: Error?
                for searchQ in fallbackQueries {
                    do {
                        let results = try await executeTorznabRequest(
                            params: [
                                URLQueryItem(name: "t", value: "search"),
                                URLQueryItem(name: "cat", value: "5000"),
                                URLQueryItem(name: "q", value: searchQ)
                            ],
                            config: config
                        )
                        combined.append(contentsOf: results)
                    } catch {
                        lastError = error
                    }
                }
                if combined.isEmpty, let lastError {
                    throw lastError
                }
            }

            return Array(Self.deduplicateAndSort(combined).prefix(config.maxResults))
        }
    }

    private func executeTorznabRequest(
        params: [URLQueryItem],
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        guard var components = URLComponents(string: config.endpointURL) else {
            throw MagnetProviderError.invalidEndpointURL
        }
        var existing = components.queryItems ?? []
        existing.append(contentsOf: params)
        if !config.apiKey.isEmpty && !existing.contains(where: { $0.name.lowercased() == "apikey" }) {
            existing.append(URLQueryItem(name: "apikey", value: config.apiKey))
        }
        components.queryItems = existing

        guard let url = components.url else {
            throw MagnetProviderError.invalidEndpointURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/rss+xml, application/xml, text/xml, */*", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MagnetProviderError.badHTTPStatus(http.statusCode)
        }

        let parser = TorznabXMLParser()
        return parser.parse(data: data)
    }

    // MARK: - Custom JSON Endpoint
    /// Supports placeholders `{query}`, `{title}`, `{year}`, `{imdb_id}`, `{tmdb_id}`, `{media_type}`, `{season}` or appends query items automatically.
    private func fetchCustomJSON(
        query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        var rawURL = config.endpointURL
        let hasPlaceholders = rawURL.contains("{")
        let baseTitle = query.originalTitle.isEmpty ? query.title : query.originalTitle

        let searchPhrase: String
        if query.mediaType == .tv {
            if let season = query.seasonNumber, season > 0 {
                searchPhrase = "\(baseTitle) \(String(format: "S%02d", season))"
            } else {
                searchPhrase = baseTitle
            }
        } else {
            searchPhrase = query.releaseYear > 0 ? "\(baseTitle) \(query.releaseYear)" : baseTitle
        }

        let seasonText = query.seasonNumber.map { String($0) } ?? ""

        if hasPlaceholders {
            let encodedQuery = searchPhrase
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let encodedTitle = query.title
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            rawURL = rawURL
                .replacingOccurrences(of: "{query}", with: encodedQuery)
                .replacingOccurrences(of: "{title}", with: encodedTitle)
                .replacingOccurrences(of: "{year}", with: "\(query.releaseYear)")
                .replacingOccurrences(of: "{imdb_id}", with: query.imdbID ?? "")
                .replacingOccurrences(of: "{tmdb_id}", with: query.tmdbID.map { String($0) } ?? "")
                .replacingOccurrences(of: "{media_type}", with: query.mediaType.rawValue)
                .replacingOccurrences(of: "{season}", with: seasonText)
        }

        guard var components = URLComponents(string: rawURL) else {
            throw MagnetProviderError.invalidEndpointURL
        }

        if !hasPlaceholders {
            var qItems = components.queryItems ?? []
            qItems.append(URLQueryItem(name: "q", value: searchPhrase))
            qItems.append(URLQueryItem(name: "media_type", value: query.mediaType.rawValue))
            if let imdb = query.imdbID, !imdb.isEmpty {
                qItems.append(URLQueryItem(name: "imdb_id", value: imdb))
            }
            if let tmdb = query.tmdbID {
                qItems.append(URLQueryItem(name: "tmdb_id", value: "\(tmdb)"))
            }
            if let season = query.seasonNumber, season > 0 {
                qItems.append(URLQueryItem(name: "season", value: "\(season)"))
            }
            components.queryItems = qItems
        }

        guard let url = components.url else {
            throw MagnetProviderError.invalidEndpointURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !config.apiKey.isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
            request.setValue(config.apiKey, forHTTPHeaderField: "X-API-Key")
        }

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MagnetProviderError.badHTTPStatus(http.statusCode)
        }

        let jsonObj = try JSONSerialization.jsonObject(with: data)
        let rawDictionaries: [[String: Any]]

        if let array = jsonObj as? [[String: Any]] {
            rawDictionaries = array
        } else if let dict = jsonObj as? [String: Any] {
            rawDictionaries = Self.firstDictionaryArray(
                in: dict,
                keys: ["results", "items", "torrents", "magnets", "data"]
            )
        } else {
            throw MagnetProviderError.malformedPayload
        }

        var parsed: [MagnetLinkItem] = []
        for entry in rawDictionaries {
            let title = Self.firstString(in: entry, keys: ["title", "name", "release"]) ?? query.title
            let directMagnet = Self.firstString(
                in: entry,
                keys: ["magnet", "magnetUrl", "magnet_uri", "magnetURI", "url"]
            )
            let infoHash = Self.firstString(in: entry, keys: ["infoHash", "info_hash", "hash"])

            guard let magnetURI = MagnetURIBuilder.normalizeOrBuild(
                directURI: directMagnet,
                infoHash: infoHash,
                displayName: title
            ) else {
                continue
            }

            let explicitQuality = Self.firstString(in: entry, keys: ["quality", "resolution"])
            let quality = explicitQuality ?? MagnetURIBuilder.detectQuality(in: title)

            let explicitBytes = Self.firstInt64(
                in: entry,
                keys: ["sizeBytes", "size_bytes", "bytes", "size"]
            )

            let sizeStr: String
            if let formatted = Self.firstString(in: entry, keys: ["sizeFormatted", "size_str"]),
               !formatted.isEmpty {
                sizeStr = formatted
            } else if let strSize = entry["size"] as? String,
                      !strSize.isEmpty,
                      !strSize.allSatisfy({ $0.isNumber }) {
                sizeStr = strSize
            } else if let bytes = explicitBytes, bytes > 0 {
                sizeStr = MagnetURIBuilder.formatBytes(bytes)
            } else {
                sizeStr = ""
            }

            let resolvedBytes: Int64?
            if let bytes = explicitBytes, bytes > 0 {
                resolvedBytes = bytes
            } else if !sizeStr.isEmpty {
                let parsedSize = MagnetURIBuilder.parseSize(sizeStr)
                resolvedBytes = parsedSize > 0 ? parsedSize : nil
            } else {
                resolvedBytes = nil
            }

            let seeders = Self.firstInt(in: entry, keys: ["seeders", "seeds"])
            let peers = Self.firstInt(in: entry, keys: ["peers", "leechers", "leeches"])
            let source = Self.firstString(in: entry, keys: ["indexer", "source"]) ?? "JSON API"

            let cleanTitle = title
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let item = MagnetLinkItem(
                id: infoHash?.lowercased() ?? UUID().uuidString,
                title: cleanTitle,
                magnetURI: magnetURI,
                quality: quality,
                sizeFormatted: sizeStr,
                seeders: seeders,
                sourceName: source,
                peers: peers,
                sizeBytes: resolvedBytes
            )
            parsed.append(item)
        }

        return Array(Self.deduplicateAndSort(parsed).prefix(config.maxResults))
    }

    // MARK: - JSON Lookup Helpers
    private static func firstDictionaryArray(in dict: [String: Any], keys: [String]) -> [[String: Any]] {
        for key in keys {
            if let list = dict[key] as? [[String: Any]] {
                return list
            }
        }
        return []
    }

    private static func firstString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let str = dict[key] as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }
        return nil
    }

    private static func firstInt(in dict: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let num = dict[key] as? NSNumber {
                return num.intValue
            }
            if let str = dict[key] as? String,
               let parsed = Int(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    private static func firstInt64(in dict: [String: Any], keys: [String]) -> Int64? {
        for key in keys {
            if let num = dict[key] as? NSNumber {
                return num.int64Value
            }
            if let str = dict[key] as? String,
               let parsed = Int64(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    // MARK: - Deduplication
    private static func deduplicateAndSort(_ items: [MagnetLinkItem]) -> [MagnetLinkItem] {
        var seen = Set<String>()
        var unique: [MagnetLinkItem] = []
        let sorted = MagnetSortOption.bestQuality.sort(items)
        for item in sorted {
            let key = (item.infoHash ?? item.id).lowercased()
            if seen.insert(key).inserted {
                unique.append(item)
            }
        }
        return unique
    }
}

// MARK: - Magnet URI Sanitizer & Builder
enum MagnetURIBuilder {
    static func normalizeOrBuild(
        directURI: String?,
        infoHash: String?,
        displayName: String
    ) -> String? {
        if let direct = directURI?.trimmingCharacters(in: .whitespacesAndNewlines),
           direct.lowercased().hasPrefix("magnet:?") {
            return direct
        }

        if let hash = infoHash?.trimmingCharacters(in: .whitespacesAndNewlines),
           isValidInfoHash(hash) {
            let cleanName = displayName.isEmpty ? "Release" : displayName
            let dn = cleanName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Release"
            return "magnet:?xt=urn:btih:\(hash.lowercased())&dn=\(dn)"
        }
        return nil
    }

    static func isValidInfoHash(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = trimmed.count
        if count == 40 {
            return trimmed.allSatisfy { $0.isHexDigit }
        }
        if count == 32 {
            // Base32 info hash (A-Z, 2-7)
            return trimmed.uppercased().allSatisfy { ("A"..."Z").contains($0) || ("2"..."7").contains($0) }
        }
        return false
    }

    static func detectQuality(in text: String) -> String {
        if let res = ReleaseNameParser.parse(text).resolution {
            return res
        }
        return "HD"
    }

    static func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let tb = Double(bytes) / 1_099_511_627_776.0
        if tb >= 1.0 {
            return String(format: "%.2f TB", tb)
        }
        let gb = Double(bytes) / 1_073_741_824.0
        if gb >= 1.0 {
            return String(format: "%.1f GB", gb)
        }
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1.0 {
            return String(format: "%.0f MB", mb)
        }
        let kb = Double(bytes) / 1024.0
        return String(format: "%.0f KB", max(1.0, kb))
    }

    /// Parses human-readable size labels like "27.9 GB", "1.4 TB", "850 MB", "27,9 GiB" into bytes.
    static func parseSize(_ formatted: String) -> Int64 {
        let trimmed = formatted
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return 0 }

        if let rawBytes = Int64(trimmed), rawBytes > 0 {
            return rawBytes
        }

        let pattern = #"([0-9]+(?:\.[0-9]+)?)\s*(tb|tib|gb|gib|mb|mib|kb|kib|b)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return 0
        }
        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        guard let match = regex.firstMatch(in: trimmed, options: [], range: nsRange),
              let numberRange = Range(match.range(at: 1), in: trimmed),
              let value = Double(trimmed[numberRange]),
              value > 0 else {
            return 0
        }

        var unit = ""
        if match.numberOfRanges > 2,
           match.range(at: 2).location != NSNotFound,
           let unitRange = Range(match.range(at: 2), in: trimmed) {
            unit = trimmed[unitRange].lowercased()
        }

        let multiplier: Double
        switch unit {
        case "tb", "tib":
            multiplier = 1_099_511_627_776.0
        case "gb", "gib":
            multiplier = 1_073_741_824.0
        case "mb", "mib":
            multiplier = 1_048_576.0
        case "kb", "kib":
            multiplier = 1_024.0
        default:
            multiplier = 1.0
        }

        return Int64((value * multiplier).rounded())
    }

    /// Extracts the `dn` (Display Name) parameter from a `magnet:?` URI for manual entry.
    static func extractDisplayName(from magnetURI: String) -> String? {
        let trimmed = magnetURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("magnet:?") else { return nil }

        // Replace "+" with "%20" in query portion before URLComponents decodes percent-encoding
        let plusNormalized: String
        if let qIndex = trimmed.firstIndex(of: "?") {
            let prefix = String(trimmed[...qIndex])
            let query = String(trimmed[trimmed.index(after: qIndex)...])
                .replacingOccurrences(of: "+", with: "%20")
            plusNormalized = prefix + query
        } else {
            plusNormalized = trimmed
        }

        if let components = URLComponents(string: plusNormalized),
           let dn = components.queryItems?.first(where: { $0.name.lowercased() == "dn" })?.value {
            let clean = dn.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { return clean }
        }

        // Fallback manual parameter scan if magnet contains unescaped characters
        let queryPart = String(trimmed.dropFirst("magnet:?".count))
        for pair in queryPart.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 && kv[0].lowercased() == "dn" {
                let rawValue = String(kv[1]).replacingOccurrences(of: "+", with: " ")
                let decoded = rawValue.removingPercentEncoding ?? rawValue
                let clean = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { return clean }
            }
        }
        return nil
    }
}

// MARK: - Lightweight Torznab RSS/XML Parser
private final class TorznabXMLParser: NSObject, XMLParserDelegate {
    private var items: [MagnetLinkItem] = []

    private var insideItem = false
    private var currentElement = ""
    private var currentTitle = ""
    private var currentLink = ""
    private var currentSizeText = ""
    private var currentEnclosureURL: String?
    private var currentEnclosureLength: Int64?
    private var currentMagnetAttr: String?
    private var currentInfoHash: String?
    private var currentSeeders: Int?
    private var currentPeers: Int?
    private var currentGrabs: Int?
    private var currentIndexerName = ""

    func parse(data: Data) -> [MagnetLinkItem] {
        items = []
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName.lowercased()
        if currentElement == "item" {
            insideItem = true
            currentTitle = ""
            currentLink = ""
            currentSizeText = ""
            currentEnclosureURL = nil
            currentEnclosureLength = nil
            currentMagnetAttr = nil
            currentInfoHash = nil
            currentSeeders = nil
            currentPeers = nil
            currentGrabs = nil
            currentIndexerName = ""
        } else if insideItem {
            if currentElement == "enclosure" {
                if let url = attributeDict["url"], url.lowercased().hasPrefix("magnet:?") {
                    currentEnclosureURL = url
                }
                if let lengthStr = attributeDict["length"], let len = Int64(lengthStr), len > 0 {
                    currentEnclosureLength = len
                }
            } else if currentElement.hasSuffix("attr"),
                      let name = attributeDict["name"]?.lowercased(),
                      let value = attributeDict["value"] {
                switch name {
                case "magneturl":
                    currentMagnetAttr = value
                case "infohash":
                    currentInfoHash = value
                case "seeders":
                    currentSeeders = Int(value)
                case "peers", "leechers":
                    currentPeers = Int(value)
                case "grabs":
                    currentGrabs = Int(value)
                case "size":
                    if currentSizeText.isEmpty { currentSizeText = value }
                default:
                    break
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem else { return }
        switch currentElement {
        case "title":
            currentTitle += string
        case "link":
            currentLink += string
        case "size":
            currentSizeText += string
        case "prowlarrindexer", "jackettindexer":
            currentIndexerName += string
        default:
            break
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard elementName.lowercased() == "item", insideItem else { return }
        insideItem = false

        let cleanTitle = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLink = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateDirect = currentMagnetAttr
            ?? currentEnclosureURL
            ?? (trimmedLink.lowercased().hasPrefix("magnet:?") ? trimmedLink : nil)

        guard let validMagnet = MagnetURIBuilder.normalizeOrBuild(
            directURI: candidateDirect,
            infoHash: currentInfoHash,
            displayName: cleanTitle
        ) else {
            return
        }

        let parsedSize = Int64(currentSizeText.trimmingCharacters(in: .whitespacesAndNewlines))
        let bytes = (parsedSize != nil && parsedSize! > 0)
            ? parsedSize!
            : (currentEnclosureLength ?? 0)
        let cleanSource = currentIndexerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPeers = currentPeers ?? currentGrabs

        let item = MagnetLinkItem(
            id: currentInfoHash?.lowercased() ?? UUID().uuidString,
            title: cleanTitle,
            magnetURI: validMagnet,
            quality: MagnetURIBuilder.detectQuality(in: cleanTitle),
            sizeFormatted: MagnetURIBuilder.formatBytes(bytes),
            seeders: currentSeeders,
            sourceName: cleanSource.isEmpty ? "Torznab" : cleanSource,
            peers: resolvedPeers,
            sizeBytes: bytes > 0 ? bytes : nil
        )
        items.append(item)
    }
}
