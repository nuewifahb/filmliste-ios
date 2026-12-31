import Foundation

/// Configurable Magnet-Link Service supporting native Stremio Addons, self-hosted Torznab (Prowlarr/Jackett/Bitmagnet), and Custom JSON endpoints.
struct ConfigurableMagnetService: MagnetLinkProvider {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 14
        return URLSession(configuration: cfg)
    }()

    private static let rfc3986Unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))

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

    // MARK: - Dual Torrent Engine (Parallel Stremio Addon + Torznab)
    func searchDualSources(
        for query: MagnetSearchQuery,
        config: DualTorrentConfiguration
    ) async throws -> [MagnetLinkItem] {
        guard config.hasAnyEnabled else { return [] }

        let stremioService = StremioAddonService()
        let torznabConfig = MagnetIndexerConfiguration(
            mode: .torznab,
            endpointURL: config.torznabEndpointURL.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKey: config.torznabAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
            maxResults: config.maxResults
        )

        enum SourceResult: Sendable {
            case success([MagnetLinkItem])
            case failure(Error)
        }

        async let stremioOutcome: SourceResult? = {
            guard config.isStremioActive else { return nil }
            guard let imdb = query.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  imdb.lowercased().hasPrefix("tt") else {
                return .failure(StremioAddonError.missingIMDbID)
            }
            do {
                let items = try await stremioService.fetchStreams(
                    imdbID: imdb,
                    mediaType: query.mediaType,
                    season: query.seasonNumber,
                    episode: query.episodeNumber,
                    addonURL: config.stremioAddonURL,
                    addonLabelFallback: config.stremioAddonName,
                    maxResults: config.maxResults
                )
                return .success(items)
            } catch {
                return .failure(error)
            }
        }()

        async let torznabOutcome: SourceResult? = {
            guard config.isTorznabActive else { return nil }
            do {
                let items = try await fetchTorznab(query: query, config: torznabConfig)
                return .success(items)
            } catch {
                return .failure(error)
            }
        }()

        let results = await (stremioOutcome, torznabOutcome)
        var combined: [MagnetLinkItem] = []
        var errors: [Error] = []

        if let sRes = results.0 {
            switch sRes {
            case .success(let items): combined.append(contentsOf: items)
            case .failure(let err): errors.append(err)
            }
        }
        if let tRes = results.1 {
            switch tRes {
            case .success(let items): combined.append(contentsOf: items)
            case .failure(let err): errors.append(err)
            }
        }

        // Never swallow an error when zero results were found across active sources
        if combined.isEmpty, let firstErr = errors.first {
            throw firstErr
        }

        return Array(Self.mergeAndDeduplicate(combined).prefix(config.maxResults))
    }

    // MARK: - Torznab XML (Prowlarr / Jackett / Bitmagnet)
    private func fetchTorznab(
        query: MagnetSearchQuery,
        config: MagnetIndexerConfiguration
    ) async throws -> [MagnetLinkItem] {
        let cleanIMDb = query.imdbID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let baseTitle = query.originalTitle.isEmpty ? query.title : query.originalTitle
        let episodeTag: String? = (query.mediaType == .tv && query.seasonNumber != nil && query.episodeNumber != nil)
            ? String(format: "S%02dE%02d", max(1, query.seasonNumber!), max(1, query.episodeNumber!))
            : nil

        switch query.mediaType {
        case .movie:
            if !cleanIMDb.isEmpty {
                let imdbResults = (try? await executeTorznabRequest(
                    params: [
                        URLQueryItem(name: "t", value: "movie"),
                        URLQueryItem(name: "imdbid", value: cleanIMDb)
                    ],
                    config: config,
                    episodeTag: nil
                )) ?? []
                if !imdbResults.isEmpty {
                    let sorted = MagnetSortOption.bestQuality.sort(Self.mergeAndDeduplicate(imdbResults))
                    return Array(sorted.prefix(config.maxResults))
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
                config: config,
                episodeTag: nil
            )
            let sorted = MagnetSortOption.bestQuality.sort(Self.mergeAndDeduplicate(fallbackResults))
            return Array(sorted.prefix(config.maxResults))

        case .tv:
            var combined: [MagnetLinkItem] = []

            // 1. Run IMDb TV episode + season-pack queries concurrently
            if !cleanIMDb.isEmpty {
                var paramSets: [[URLQueryItem]] = []
                if let season = query.seasonNumber, season > 0,
                   let episode = query.episodeNumber, episode > 0 {
                    paramSets.append([
                        URLQueryItem(name: "t", value: "tvsearch"),
                        URLQueryItem(name: "imdbid", value: cleanIMDb),
                        URLQueryItem(name: "season", value: "\(season)"),
                        URLQueryItem(name: "ep", value: "\(episode)")
                    ])
                }

                var seasonParams = [
                    URLQueryItem(name: "t", value: "tvsearch"),
                    URLQueryItem(name: "imdbid", value: cleanIMDb)
                ]
                if let season = query.seasonNumber, season > 0 {
                    seasonParams.append(URLQueryItem(name: "season", value: "\(season)"))
                }
                paramSets.append(seasonParams)

                await withTaskGroup(of: [MagnetLinkItem].self) { group in
                    for params in paramSets {
                        group.addTask {
                            (try? await self.executeTorznabRequest(
                                params: params,
                                config: config,
                                episodeTag: episodeTag
                            )) ?? []
                        }
                    }
                    for await batch in group {
                        combined.append(contentsOf: batch)
                    }
                }
            }

            // 2. Run text fallback TV queries concurrently when IMDb search returned fewer than maxResults
            if combined.count < config.maxResults {
                let fallbackQueries: [String]
                if let season = query.seasonNumber, season > 0 {
                    if let episode = query.episodeNumber, episode > 0 {
                        let seTag = String(format: "S%02dE%02d", season, episode)
                        let sTag = String(format: "S%02d", season)
                        fallbackQueries = ["\(baseTitle) \(seTag)", "\(baseTitle) \(sTag)"]
                    } else {
                        fallbackQueries = ["\(baseTitle) \(String(format: "S%02d", season))"]
                    }
                } else {
                    fallbackQueries = [
                        "\(baseTitle) Complete",
                        "\(baseTitle) S01"
                    ]
                }

                enum FallbackOutcome: Sendable {
                    case items([MagnetLinkItem])
                    case failed(Error)
                }

                var firstError: Error?
                await withTaskGroup(of: FallbackOutcome.self) { group in
                    for searchQ in fallbackQueries {
                        group.addTask {
                            do {
                                let res = try await self.executeTorznabRequest(
                                    params: [
                                        URLQueryItem(name: "t", value: "search"),
                                        URLQueryItem(name: "cat", value: "5000"),
                                        URLQueryItem(name: "q", value: searchQ)
                                    ],
                                    config: config,
                                    episodeTag: episodeTag
                                )
                                return .items(res)
                            } catch {
                                return .failed(error)
                            }
                        }
                    }

                    for await outcome in group {
                        switch outcome {
                        case .items(let res):
                            combined.append(contentsOf: res)
                        case .failed(let err):
                            if firstError == nil {
                                firstError = err
                            }
                        }
                    }
                }

                if combined.isEmpty, let firstError {
                    throw firstError
                }
            }

            let sorted = MagnetSortOption.bestQuality.sort(Self.mergeAndDeduplicate(combined))
            return Array(sorted.prefix(config.maxResults))
        }
    }

    private func executeTorznabRequest(
        params: [URLQueryItem],
        config: MagnetIndexerConfiguration,
        episodeTag: String? = nil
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

        let (data, response) = try await Self.session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MagnetProviderError.badHTTPStatus(http.statusCode)
        }

        let parser = TorznabXMLParser()
        return parser.parse(data: data, episodeTag: episodeTag)
    }

    // MARK: - Custom JSON Endpoint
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
            // Strictly RFC 3986 unreserved characters so '&', '=', '+', '#' in titles like "Fast & Furious" are encoded
            let encodedQuery = searchPhrase
                .addingPercentEncoding(withAllowedCharacters: Self.rfc3986Unreserved) ?? ""
            let encodedTitle = query.title
                .addingPercentEncoding(withAllowedCharacters: Self.rfc3986Unreserved) ?? ""
            let encodedIMDb = (query.imdbID ?? "")
                .addingPercentEncoding(withAllowedCharacters: Self.rfc3986Unreserved) ?? ""
            rawURL = rawURL
                .replacingOccurrences(of: "{query}", with: encodedQuery)
                .replacingOccurrences(of: "{title}", with: encodedTitle)
                .replacingOccurrences(of: "{year}", with: "\(query.releaseYear)")
                .replacingOccurrences(of: "{imdb_id}", with: encodedIMDb)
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

        let (data, response) = try await Self.session.data(for: request)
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

        let sorted = MagnetSortOption.bestQuality.sort(Self.mergeAndDeduplicate(parsed))
        return Array(sorted.prefix(config.maxResults))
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

    // MARK: - Dual-Source Merge & Deduplication (Preserves Incoming Native Order, Manual Ownership & TV Episode Scope)
    static func mergeAndDeduplicate(_ items: [MagnetLinkItem]) -> [MagnetLinkItem] {
        var order: [String] = []
        var byKey: [String: MagnetLinkItem] = [:]

        for item in items where item.isValidMagnet {
            let baseHash = (item.infoHash ?? item.id).lowercased()
            let episodeScope = item.episodeTag?.uppercased() ?? "pack"
            let key = "\(baseHash)|\(episodeScope)"

            if let existing = byKey[key] {
                let existingSeeds = existing.seeders ?? -1
                let incomingSeeds = item.seeders ?? -1
                let pickIncoming: Bool
                if incomingSeeds != existingSeeds {
                    pickIncoming = incomingSeeds > existingSeeds
                } else {
                    let existingMetaLen = existing.rawMetadataText?.count ?? 0
                    let incomingMetaLen = item.rawMetadataText?.count ?? 0
                    pickIncoming = incomingMetaLen > existingMetaLen
                        || (existing.resolvedSizeBytes == 0 && item.resolvedSizeBytes > 0)
                }

                var winner = pickIncoming ? item : existing
                let loser = pickIncoming ? existing : item

                // Never lose manual user ownership when an indexer returns the same infoHash
                if winner.addedManually == true || loser.addedManually == true {
                    winner.addedManually = true
                }

                if winner.torrentDownloadURL == nil || winner.torrentDownloadURL?.isEmpty == true {
                    winner.torrentDownloadURL = loser.torrentDownloadURL
                }
                if winner.sizeBytes == nil || (winner.sizeBytes ?? 0) == 0 {
                    winner.sizeBytes = loser.sizeBytes
                    if winner.sizeFormatted.isEmpty {
                        winner.sizeFormatted = loser.sizeFormatted
                    }
                }
                if winner.peers == nil {
                    winner.peers = loser.peers
                }
                if winner.fileIdx == nil {
                    winner.fileIdx = loser.fileIdx
                }
                if winner.rawMetadataText == nil || winner.rawMetadataText?.isEmpty == true {
                    winner.rawMetadataText = loser.rawMetadataText
                }
                if !winner.magnetURI.contains("&tr=") && loser.magnetURI.contains("&tr=") {
                    winner.magnetURI = loser.magnetURI
                }

                // Append distinct origin badge without erasing tracker detail (e.g. "Torrentio • 1337x + Torznab")
                let winOrigin = winner.providerOrigin ?? ""
                let loseOrigin = loser.providerOrigin ?? ""
                if !winOrigin.isEmpty && !loseOrigin.isEmpty &&
                    winOrigin.caseInsensitiveCompare(loseOrigin) != .orderedSame &&
                    !winner.sourceName.localizedCaseInsensitiveContains(loseOrigin) {
                    let baseSource = winner.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
                    winner.sourceName = baseSource.isEmpty
                        ? "\(winOrigin) + \(loseOrigin)"
                        : "\(baseSource) + \(loseOrigin)"
                }

                byKey[key] = winner
            } else {
                order.append(key)
                byKey[key] = item
            }
        }

        return order.compactMap { byKey[$0] }
    }
}

// MARK: - Magnet URI Sanitizer & Builder
enum MagnetURIBuilder {
    private static let rfc3986Unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
    private static let regexHumanSize = try! NSRegularExpression(
        pattern: #"([0-9]+(?:\.[0-9]+)?)\s*(tb|tib|gb|gib|mb|mib|kb|kib|b)?"#,
        options: [.caseInsensitive]
    )

    static func buildMagnetURI(
        infoHash: String,
        displayName: String,
        trackers: [String] = []
    ) -> String {
        let cleanHash = infoHash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanName = displayName.isEmpty ? "Release" : displayName
        let encodedName = cleanName.addingPercentEncoding(withAllowedCharacters: rfc3986Unreserved) ?? "Release"

        var uri = "magnet:?xt=urn:btih:\(cleanHash)&dn=\(encodedName)"
        var seenTrackers = Set<String>()
        for tracker in trackers {
            let trimmed = tracker.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seenTrackers.insert(trimmed.lowercased()).inserted else { continue }
            if let encodedTracker = trimmed.addingPercentEncoding(withAllowedCharacters: rfc3986Unreserved) {
                uri += "&tr=\(encodedTracker)"
            }
        }
        return uri
    }

    static func normalizeOrBuild(
        directURI: String?,
        infoHash: String?,
        displayName: String
    ) -> String? {
        if let direct = directURI?.trimmingCharacters(in: .whitespacesAndNewlines) {
            let lower = direct.lowercased()
            if lower.hasPrefix("magnet:?"),
               lower.contains("urn:btih:") || lower.contains("urn:btmh:") {
                if let range = lower.range(of: "urn:btih:") {
                    let tail = lower[range.upperBound...]
                    let extracted = String(tail.prefix { $0.isLetter || $0.isNumber })
                    if isValidInfoHash(extracted) {
                        return direct
                    }
                } else {
                    return direct
                }
            }
        }

        if let hash = infoHash?.trimmingCharacters(in: .whitespacesAndNewlines),
           isValidInfoHash(hash) {
            return buildMagnetURI(
                infoHash: hash,
                displayName: displayName,
                trackers: StremioAddonService.defaultPublicTrackers
            )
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

        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        guard let match = regexHumanSize.firstMatch(in: trimmed, options: [], range: nsRange),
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
    private var currentGuid = ""
    private var currentSizeText = ""
    private var currentEnclosureURL: String?
    private var currentTorrentDownloadURL: String?
    private var currentEnclosureLength: Int64?
    private var currentMagnetAttr: String?
    private var currentInfoHash: String?
    private var currentSeeders: Int?
    private var currentPeers: Int?
    private var currentIndexerName = ""
    private var activeEpisodeTag: String?

    func parse(data: Data, episodeTag: String? = nil) -> [MagnetLinkItem] {
        items = []
        activeEpisodeTag = episodeTag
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
            currentGuid = ""
            currentSizeText = ""
            currentEnclosureURL = nil
            currentTorrentDownloadURL = nil
            currentEnclosureLength = nil
            currentMagnetAttr = nil
            currentInfoHash = nil
            currentSeeders = nil
            currentPeers = nil
            currentIndexerName = ""
        } else if insideItem {
            if currentElement == "enclosure" {
                if let url = attributeDict["url"]?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                    let lower = url.lowercased()
                    if lower.hasPrefix("magnet:?") {
                        currentEnclosureURL = url
                    } else if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                        currentTorrentDownloadURL = url
                    }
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
                case "size":
                    if currentSizeText.isEmpty { currentSizeText = value }
                default:
                    break
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem, !currentElement.isEmpty else { return }
        switch currentElement {
        case "title":
            currentTitle += string
        case "link":
            currentLink += string
        case "guid":
            currentGuid += string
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
        // Always reset currentElement so whitespace between XML tags never leaks into parsed fields
        defer { currentElement = "" }

        guard elementName.lowercased() == "item", insideItem else { return }
        insideItem = false

        let cleanTitle = currentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLink = currentLink.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedGuid = currentGuid.trimmingCharacters(in: .whitespacesAndNewlines)

        let candidateDirect = currentMagnetAttr
            ?? currentEnclosureURL
            ?? (trimmedLink.lowercased().hasPrefix("magnet:?") ? trimmedLink : nil)
            ?? (trimmedGuid.lowercased().hasPrefix("magnet:?") ? trimmedGuid : nil)

        let resolvedInfoHash = currentInfoHash
            ?? (MagnetURIBuilder.isValidInfoHash(trimmedGuid) ? trimmedGuid : nil)

        guard let validMagnet = MagnetURIBuilder.normalizeOrBuild(
            directURI: candidateDirect,
            infoHash: resolvedInfoHash,
            displayName: cleanTitle
        ) else {
            return
        }

        let resolvedTorrentURL: String? = {
            if let direct = currentTorrentDownloadURL, !direct.isEmpty {
                return direct
            }
            let lowerLink = trimmedLink.lowercased()
            if lowerLink.hasPrefix("http://") || lowerLink.hasPrefix("https://") {
                return trimmedLink
            }
            return nil
        }()

        let parsedSize = Int64(currentSizeText.trimmingCharacters(in: .whitespacesAndNewlines))
        let bytes = (parsedSize != nil && parsedSize! > 0)
            ? parsedSize!
            : (currentEnclosureLength ?? 0)
        let cleanSource = currentIndexerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let formattedSource: String
        if cleanSource.isEmpty || cleanSource.caseInsensitiveCompare("Torznab") == .orderedSame {
            formattedSource = "Torznab"
        } else {
            formattedSource = "Torznab • \(cleanSource)"
        }

        let item = MagnetLinkItem(
            id: "\(resolvedInfoHash?.lowercased() ?? UUID().uuidString)-\(activeEpisodeTag ?? "m")",
            title: cleanTitle,
            magnetURI: validMagnet,
            quality: MagnetURIBuilder.detectQuality(in: cleanTitle),
            sizeFormatted: MagnetURIBuilder.formatBytes(bytes),
            seeders: currentSeeders,
            sourceName: formattedSource,
            peers: currentPeers,
            sizeBytes: bytes > 0 ? bytes : nil,
            addedManually: false,
            torrentDownloadURL: resolvedTorrentURL,
            providerOrigin: "Torznab",
            fileIdx: nil,
            episodeTag: activeEpisodeTag,
            rawMetadataText: cleanTitle
        )
        items.append(item)
    }
}
