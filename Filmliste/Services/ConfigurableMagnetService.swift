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
        // Try IMDb lookup first if available, else title + year query
        if let imdb = query.imdbID, !imdb.isEmpty {
            let imdbResults = try await executeTorznabRequest(
                params: [
                    URLQueryItem(name: "t", value: "movie"),
                    URLQueryItem(name: "imdbid", value: imdb)
                ],
                config: config
            )
            if !imdbResults.isEmpty {
                return Array(imdbResults.prefix(config.maxResults))
            }
        }

        let searchTerm = "\(query.originalTitle) \(query.releaseYear)"
        let fallbackResults = try await executeTorznabRequest(
            params: [
                URLQueryItem(name: "t", value: "search"),
                URLQueryItem(name: "cat", value: "2000"),
                URLQueryItem(name: "q", value: searchTerm)
            ],
            config: config
        )
        return Array(fallbackResults.prefix(config.maxResults))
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
        let items = parser.parse(data: data)
        return items.sorted { ($0.seeders ?? 0) > ($1.seeders ?? 0) }
    }

    // MARK: - Custom JSON Endpoint
    /// Supports placeholders `{query}`, `{title}`, `{year}`, `{imdb_id}`, `{tmdb_id}` or appends query items automatically.
    private func fetchCustomJSON(
        query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        var rawURL = config.endpointURL
        let hasPlaceholders = rawURL.contains("{")

        if hasPlaceholders {
            let encodedQuery = "\(query.originalTitle) \(query.releaseYear)"
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let encodedTitle = query.title
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            rawURL = rawURL
                .replacingOccurrences(of: "{query}", with: encodedQuery)
                .replacingOccurrences(of: "{title}", with: encodedTitle)
                .replacingOccurrences(of: "{year}", with: "\(query.releaseYear)")
                .replacingOccurrences(of: "{imdb_id}", with: query.imdbID ?? "")
                .replacingOccurrences(of: "{tmdb_id}", with: query.tmdbID.map { String($0) } ?? "")
        }

        guard var components = URLComponents(string: rawURL) else {
            throw MagnetProviderError.invalidEndpointURL
        }

        if !hasPlaceholders {
            var qItems = components.queryItems ?? []
            qItems.append(URLQueryItem(name: "q", value: "\(query.originalTitle) \(query.releaseYear)"))
            if let imdb = query.imdbID, !imdb.isEmpty {
                qItems.append(URLQueryItem(name: "imdb_id", value: imdb))
            }
            if let tmdb = query.tmdbID {
                qItems.append(URLQueryItem(name: "tmdb_id", value: "\(tmdb)"))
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
            rawDictionaries = (dict["results"] as? [[String: Any]])
                ?? (dict["streams"] as? [[String: Any]])
                ?? (dict["torrents"] as? [[String: Any]])
                ?? (dict["data"] as? [[String: Any]])
                ?? (dict["items"] as? [[String: Any]])
                ?? []
        } else {
            throw MagnetProviderError.malformedPayload
        }

        var parsed: [MagnetLinkItem] = []
        for entry in rawDictionaries {
            let title = (entry["title"] as? String)
                ?? (entry["name"] as? String)
                ?? (entry["release"] as? String)
                ?? query.title

            let directMagnet = (entry["magnet"] as? String)
                ?? (entry["magnetURI"] as? String)
                ?? (entry["magnetUrl"] as? String)
                ?? (entry["magnet_uri"] as? String)
                ?? (entry["url"] as? String)

            let infoHash = (entry["infoHash"] as? String)
                ?? (entry["info_hash"] as? String)
                ?? (entry["hash"] as? String)

            guard let magnetURI = MagnetURIBuilder.normalizeOrBuild(
                directURI: directMagnet,
                infoHash: infoHash,
                displayName: title
            ) else {
                continue
            }

            let explicitQuality = (entry["quality"] as? String) ?? (entry["resolution"] as? String)
            let quality = explicitQuality ?? MagnetURIBuilder.detectQuality(in: title)

            let sizeStr: String
            if let formatted = (entry["sizeFormatted"] as? String) ?? (entry["size_str"] as? String) {
                sizeStr = formatted
            } else if let strSize = entry["size"] as? String, !strSize.allSatisfy({ $0.isNumber }) {
                sizeStr = strSize
            } else if let bytes = (entry["size"] as? NSNumber)?.int64Value
                ?? (entry["sizeBytes"] as? NSNumber)?.int64Value
                ?? (entry["size"] as? String).flatMap({ Int64($0) }) {
                sizeStr = MagnetURIBuilder.formatBytes(bytes)
            } else {
                sizeStr = ""
            }

            let seeders = (entry["seeders"] as? NSNumber)?.intValue
                ?? (entry["seeds"] as? NSNumber)?.intValue
                ?? (entry["seeders"] as? String).flatMap({ Int($0) })

            let source = (entry["indexer"] as? String)
                ?? (entry["source"] as? String)
                ?? "JSON API"

            parsed.append(
                MagnetLinkItem(
                    id: infoHash ?? UUID().uuidString,
                    title: title.replacingOccurrences(of: "\n", with: " "),
                    magnetURI: magnetURI,
                    quality: quality,
                    sizeFormatted: sizeStr,
                    seeders: seeders,
                    sourceName: source
                )
            )
        }

        return Array(
            parsed
                .sorted { ($0.seeders ?? 0) > ($1.seeders ?? 0) }
                .prefix(config.maxResults)
        )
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
            let dn = displayName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Film"
            return "magnet:?xt=urn:btih:\(hash.lowercased())&dn=\(dn)"
        }
        return nil
    }

    static func isValidInfoHash(_ value: String) -> Bool {
        let count = value.count
        guard count == 40 || count == 32 else { return false }
        return value.allSatisfy { $0.isHexDigit || $0.isLetter || $0.isNumber }
    }

    static func detectQuality(in text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("2160p") || lower.contains("4k") || lower.contains("uhd") {
            return "4K UHD"
        }
        if lower.contains("1080p") { return "1080p" }
        if lower.contains("720p") { return "720p" }
        return "HD"
    }

    static func formatBytes(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "" }
        let gb = Double(bytes) / 1_073_741_824.0
        if gb >= 1.0 {
            return String(format: "%.1f GB", gb)
        }
        let mb = Double(bytes) / 1_048_576.0
        return String(format: "%.0f MB", mb)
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
    private var currentMagnetAttr: String?
    private var currentInfoHash: String?
    private var currentSeeders: Int?
    private var currentIndexerName = "Torznab"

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
            currentMagnetAttr = nil
            currentInfoHash = nil
            currentSeeders = nil
            currentIndexerName = "Torznab"
        } else if insideItem {
            if currentElement == "enclosure", let url = attributeDict["url"], url.lowercased().hasPrefix("magnet:?") {
                currentEnclosureURL = url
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
        let candidateDirect = currentMagnetAttr
            ?? currentEnclosureURL
            ?? (currentLink.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("magnet:?")
                ? currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
                : nil)

        guard let validMagnet = MagnetURIBuilder.normalizeOrBuild(
            directURI: candidateDirect,
            infoHash: currentInfoHash,
            displayName: cleanTitle
        ) else {
            return
        }

        let bytes = Int64(currentSizeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let cleanSource = currentIndexerName
            .replacingOccurrences(of: "Torznab", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        items.append(
            MagnetLinkItem(
                id: currentInfoHash ?? UUID().uuidString,
                title: cleanTitle,
                magnetURI: validMagnet,
                quality: MagnetURIBuilder.detectQuality(in: cleanTitle),
                sizeFormatted: MagnetURIBuilder.formatBytes(bytes),
                seeders: currentSeeders,
                sourceName: cleanSource.isEmpty ? "Torznab" : cleanSource
            )
        )
    }
}
