import Foundation

// MARK: - Search & Trending Hit (Movies & TV Series)
struct TMDBSearchHit: Codable, Hashable, Sendable, Identifiable {
    var tmdbID: Int
    var mediaType: MediaType
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var posterURL: String
    var backdropURL: String
    var voteAverage: Double
    var voteCount: Int
    var popularity: Double
    var overview: String
    var genreNames: [String]

    var id: String {
        Movie.libraryKey(type: mediaType, tmdbID: tmdbID)
    }

    init(
        tmdbID: Int,
        mediaType: MediaType = .movie,
        title: String,
        originalTitle: String = "",
        releaseYear: Int,
        posterURL: String = "",
        backdropURL: String = "",
        voteAverage: Double = 0.0,
        voteCount: Int = 0,
        popularity: Double = 0.0,
        overview: String = "",
        genreNames: [String] = []
    ) {
        self.tmdbID = tmdbID
        self.mediaType = mediaType
        self.title = title
        self.originalTitle = originalTitle.isEmpty ? title : originalTitle
        self.releaseYear = releaseYear
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.voteAverage = voteCount > 0 ? voteAverage : 0.0
        self.voteCount = voteCount
        self.popularity = popularity
        self.overview = overview
        self.genreNames = GenreCatalog.disambiguateCompositeGenres(
            genreNames,
            title: title,
            originalTitle: originalTitle.isEmpty ? title : originalTitle,
            overview: overview
        )
    }

    /// Minimal draft allowing Detail View or Quick-Add to render immediately before full indexing finishes.
    /// Strictly honest: NEVER puts TMDB `voteAverage` into `imdbRating`.
    func toMinimalDraft() -> IndexedMediaDraft {
        let validTMDB: Double? = (voteCount > 0 && voteAverage > 0)
            ? (voteAverage * 10.0).rounded() / 10.0
            : nil
        let tmdbPercent: Int? = validTMDB.map { Int(($0 * 10.0).rounded()) }

        return IndexedMediaDraft(
            id: tmdbID,
            mediaType: mediaType,
            imdbID: nil,
            title: title,
            originalTitle: originalTitle,
            releaseYear: releaseYear,
            endYear: nil,
            runtimeMinutes: 0,
            overview: overview,
            posterURL: posterURL,
            backdropURL: backdropURL,
            director: "",
            creators: [],
            imdbRating: nil,
            imdbIsEstimated: false,
            tmdbRating: validTMDB,
            tmdbRatingPercent: tmdbPercent,
            genres: genreNames,
            cast: [],
            numberOfSeasons: 0,
            numberOfEpisodes: 0,
            seriesStatus: "",
            seasons: [],
            trailerKey: nil,
            streamingProviders: [],
            magnetLinks: []
        )
    }
}

// MARK: - TMDB Service Errors
enum TMDBServiceError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case unauthorized
    case httpError(Int)

    var errorDescription: String? {
        let isEN = UserDefaults.standard.string(forKey: "filmliste.appLanguage") == "en"
        switch self {
        case .missingAPIKey:
            return isEN
                ? "Missing TMDB API key in Settings."
                : "Kein TMDB API-Schlüssel in den Einstellungen hinterlegt."
        case .invalidURL:
            return isEN
                ? "Invalid TMDB request URL."
                : "Ungültige TMDB-Anfrage."
        case .unauthorized:
            return isEN
                ? "Invalid TMDB API key (HTTP 401)."
                : "TMDB API-Schlüssel ungültig (HTTP 401)."
        case .httpError(let code):
            return isEN
                ? "TMDB server error (HTTP \(code))."
                : "TMDB-Serverfehler (HTTP \(code))."
        }
    }
}

// MARK: - TMDB v3 + OMDb Metadata & CH Streaming Provider Service
struct TMDBService: Sendable {
    private let baseURL = "https://api.themoviedb.org/3"
    private let posterBase = "https://image.tmdb.org/t/p/w500"
    private let backdropBase = "https://image.tmdb.org/t/p/w780"
    private let logoBase = "https://image.tmdb.org/t/p/w154"

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 20
        return URLSession(configuration: cfg)
    }()

    // Static TMDB Movie + TV Genre ID -> German canonical name lookup
    private static let genreLookup: [Int: String] = [
        28: "Action",
        12: "Abenteuer",
        16: "Animation",
        35: "Komödie",
        80: "Krimi",
        99: "Dokumentation",
        18: "Drama",
        10751: "Familie",
        14: "Fantasy",
        36: "Historie",
        27: "Horror",
        10402: "Musik",
        9648: "Mystery",
        10749: "Romantik",
        878: "Sci-Fi",
        10770: "TV-Film",
        53: "Thriller",
        10752: "Krieg",
        37: "Western",
        // TV specific combined genre IDs
        10759: "Action & Abenteuer",
        10762: "Familie",
        10763: "News",
        10764: "Reality",
        10765: "Sci-Fi & Fantasy",
        10766: "Drama",
        10767: "Talk",
        10768: "Krieg & Politik"
    ]

    // MARK: - Multi / Movie / TV Search
    func searchMulti(
        query: String,
        filter: MediaTypeFilter = .all,
        apiKey: String,
        language: String = "de-DE"
    ) async throws -> [TMDBSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            return searchLocalFallback(query: trimmed, filter: filter)
        }

        let endpoint: String
        switch filter {
        case .all:
            endpoint = "/search/multi"
        case .movies:
            endpoint = "/search/movie"
        case .series:
            endpoint = "/search/tv"
        }

        let data = try await performGET(
            path: endpoint,
            queryItems: [
                URLQueryItem(name: "query", value: trimmed),
                URLQueryItem(name: "include_adult", value: "false"),
                URLQueryItem(name: "language", value: Self.cleanLanguage(language)),
                URLQueryItem(name: "page", value: "1")
            ],
            apiKey: cleanKey
        )

        let decoded = try JSONDecoder().decode(TMDBMediaListResponseDTO.self, from: data)
        return mapListItems(decoded.results, forcedFilter: filter, rankQuery: trimmed)
    }

    // MARK: - Weekly Trending
    func fetchTrending(
        filter: MediaTypeFilter = .all,
        apiKey: String,
        language: String = "de-DE"
    ) async throws -> [TMDBSearchHit] {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            return trendingLocalFallback(filter: filter)
        }

        let endpoint: String
        switch filter {
        case .all:
            endpoint = "/trending/all/week"
        case .movies:
            endpoint = "/trending/movie/week"
        case .series:
            endpoint = "/trending/tv/week"
        }

        let data = try await performGET(
            path: endpoint,
            queryItems: [
                URLQueryItem(name: "language", value: Self.cleanLanguage(language))
            ],
            apiKey: cleanKey
        )

        let decoded = try JSONDecoder().decode(TMDBMediaListResponseDTO.self, from: data)
        return mapListItems(decoded.results, forcedFilter: filter)
    }

    // MARK: - Full Movie / TV Detail Fetch
    func fetchCompleteMedia(
        tmdbID: Int,
        mediaType: MediaType,
        apiKey: String,
        omdbKey: String = "",
        region: String = "CH",
        language: String = "de-DE"
    ) async throws -> IndexedMediaDraft {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            if let exact = SampleMovies.fallbackCatalog.first(where: { $0.id == tmdbID && $0.mediaType == mediaType }) {
                return exact
            }
            throw TMDBServiceError.missingAPIKey
        }

        let cleanLang = Self.cleanLanguage(language)
        switch mediaType {
        case .movie:
            return try await fetchCompleteMovie(
                tmdbID: tmdbID,
                apiKey: cleanKey,
                omdbKey: omdbKey,
                region: region,
                language: cleanLang
            )
        case .tv:
            return try await fetchCompleteTV(
                tmdbID: tmdbID,
                apiKey: cleanKey,
                omdbKey: omdbKey,
                region: region,
                language: cleanLang
            )
        }
    }

    // MARK: - External IMDb ID Lookup (for Stremio Addons)
    func fetchExternalIMDbID(
        tmdbID: Int,
        mediaType: MediaType,
        apiKey: String
    ) async -> String? {
        guard tmdbID > 0 else { return nil }
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        if !cleanKey.isEmpty {
            let path = mediaType == .tv ? "/tv/\(tmdbID)/external_ids" : "/movie/\(tmdbID)/external_ids"
            if let data = try? await performGET(path: path, queryItems: [], apiKey: cleanKey),
               let dto = try? JSONDecoder().decode(TMDBExternalIDsDTO.self, from: data),
               let imdb = Self.nonEmpty(dto.imdb_id),
               imdb.lowercased().hasPrefix("tt") {
                return imdb
            }
        }

        if let fallback = SampleMovies.fallbackCatalog.first(where: { $0.id == tmdbID && $0.mediaType == mediaType })?.imdbID,
           fallback.lowercased().hasPrefix("tt") {
            return fallback
        }
        return nil
    }

    // MARK: - Private Movie Detail
    private func fetchCompleteMovie(
        tmdbID: Int,
        apiKey: String,
        omdbKey: String,
        region: String,
        language: String
    ) async throws -> IndexedMediaDraft {
        let data = try await performGET(
            path: "/movie/\(tmdbID)",
            queryItems: [
                URLQueryItem(name: "language", value: language),
                URLQueryItem(name: "append_to_response", value: "external_ids,credits,watch/providers,videos")
            ],
            apiKey: apiKey
        )

        let detail = try JSONDecoder().decode(TMDBMovieDetailDTO.self, from: data)
        let releaseYear = Self.parseYear(from: detail.release_date) ?? 0
        let voteCount = detail.vote_count ?? 0
        let voteAvg = (voteCount > 0 ? (detail.vote_average ?? 0.0) : 0.0)
        let tmdbRating: Double? = voteAvg > 0 ? (voteAvg * 10.0).rounded() / 10.0 : nil
        let tmdbPercent: Int? = tmdbRating.map { Int(($0 * 10.0).rounded()) }
        let imdbID = Self.nonEmpty(detail.external_ids?.imdb_id) ?? Self.nonEmpty(detail.imdb_id)

        // Strictly genuine IMDb rating only (from OMDb). Never disguise TMDB vote_average as IMDb.
        let genuineIMDb = await fetchOptionalIMDbRating(imdbID: imdbID, omdbKey: omdbKey)

        let director = (detail.credits?.crew ?? [])
            .first(where: { $0.job.lowercased() == "director" })?.name ?? ""
        let topCast = (detail.credits?.cast ?? [])
            .sorted { ($0.order ?? 999) < ($1.order ?? 999) }
            .prefix(8)
            .map { $0.name }

        let providers = extractProviders(from: detail.watchProviders, region: region)
        let trailerKey = extractYouTubeTrailerKey(from: detail.videos)

        var overviewText = (detail.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if overviewText.isEmpty && language != "en-US" {
            overviewText = await fetchFallbackOverview(
                path: "/movie/\(tmdbID)",
                apiKey: apiKey
            )
        }

        let rawGenres = (detail.genres ?? []).map { $0.name }
        let genres = GenreCatalog.disambiguateCompositeGenres(
            rawGenres,
            title: detail.title,
            originalTitle: Self.nonEmpty(detail.original_title) ?? detail.title,
            overview: overviewText
        )

        return IndexedMediaDraft(
            id: detail.id,
            mediaType: .movie,
            imdbID: imdbID,
            title: detail.title,
            originalTitle: Self.nonEmpty(detail.original_title) ?? detail.title,
            releaseYear: releaseYear,
            endYear: nil,
            runtimeMinutes: detail.runtime ?? 0,
            overview: overviewText,
            posterURL: detail.poster_path.map { "\(posterBase)\($0)" } ?? "",
            backdropURL: detail.backdrop_path.map { "\(backdropBase)\($0)" } ?? "",
            director: director,
            creators: [],
            imdbRating: genuineIMDb,
            imdbIsEstimated: false,
            tmdbRating: tmdbRating,
            tmdbRatingPercent: tmdbPercent,
            genres: genres,
            cast: Array(topCast),
            numberOfSeasons: 0,
            numberOfEpisodes: 0,
            seriesStatus: "",
            seasons: [],
            trailerKey: trailerKey,
            streamingProviders: providers,
            magnetLinks: []
        )
    }

    // MARK: - Private TV Series Detail
    private func fetchCompleteTV(
        tmdbID: Int,
        apiKey: String,
        omdbKey: String,
        region: String,
        language: String
    ) async throws -> IndexedMediaDraft {
        let data = try await performGET(
            path: "/tv/\(tmdbID)",
            queryItems: [
                URLQueryItem(name: "language", value: language),
                URLQueryItem(name: "append_to_response", value: "external_ids,credits,watch/providers,videos")
            ],
            apiKey: apiKey
        )

        let detail = try JSONDecoder().decode(TMDBTVDetailDTO.self, from: data)
        let releaseYear = Self.parseYear(from: detail.first_air_date) ?? 0
        let rawStatus = detail.status ?? ""
        let mappedStatus = Self.mapSeriesStatus(rawStatus)

        let endYear: Int?
        if rawStatus == "Ended" || rawStatus == "Canceled" {
            endYear = Self.parseYear(from: detail.last_air_date)
        } else {
            endYear = nil
        }

        let avgRuntime: Int = {
            let validRuntimes = (detail.episode_run_time ?? []).filter { $0 > 0 }
            if !validRuntimes.isEmpty {
                let sum = validRuntimes.reduce(0, +)
                return Int((Double(sum) / Double(validRuntimes.count)).rounded())
            }
            if let lastEpRuntime = detail.last_episode_to_air?.runtime, lastEpRuntime > 0 {
                return lastEpRuntime
            }
            return 45
        }()

        let voteCount = detail.vote_count ?? 0
        let voteAvg = (voteCount > 0 ? (detail.vote_average ?? 0.0) : 0.0)
        let tmdbRating: Double? = voteAvg > 0 ? (voteAvg * 10.0).rounded() / 10.0 : nil
        let tmdbPercent: Int? = tmdbRating.map { Int(($0 * 10.0).rounded()) }
        let imdbID = Self.nonEmpty(detail.external_ids?.imdb_id)

        // Strictly genuine IMDb rating only (from OMDb). Never disguise TMDB vote_average as IMDb.
        let genuineIMDb = await fetchOptionalIMDbRating(imdbID: imdbID, omdbKey: omdbKey)

        let creators = (detail.created_by ?? []).map { $0.name }.filter { !$0.isEmpty }
        let directorFallback = (detail.credits?.crew ?? [])
            .first(where: { $0.job.lowercased() == "director" || $0.job.lowercased() == "executive producer" })?.name ?? ""
        let primaryCreatorLabel = creators.first ?? directorFallback

        let topCast = (detail.credits?.cast ?? [])
            .sorted { ($0.order ?? 999) < ($1.order ?? 999) }
            .prefix(8)
            .map { $0.name }

        let seasons: [SeasonInfo] = (detail.seasons ?? [])
            .filter { $0.season_number > 0 }
            .sorted { $0.season_number < $1.season_number }
            .map { dto in
                let cleanName = Self.nonEmpty(dto.name) ?? "Staffel \(dto.season_number)"
                return SeasonInfo(
                    number: dto.season_number,
                    name: cleanName,
                    episodeCount: dto.episode_count ?? 0,
                    airYear: Self.parseYear(from: dto.air_date)
                )
            }

        let providers = extractProviders(from: detail.watchProviders, region: region)
        let trailerKey = extractYouTubeTrailerKey(from: detail.videos)

        var overviewText = (detail.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if overviewText.isEmpty && language != "en-US" {
            overviewText = await fetchFallbackOverview(
                path: "/tv/\(tmdbID)",
                apiKey: apiKey
            )
        }

        let rawGenres = (detail.genres ?? []).map { $0.name }
        let genres = GenreCatalog.disambiguateCompositeGenres(
            rawGenres,
            title: detail.name,
            originalTitle: Self.nonEmpty(detail.original_name) ?? detail.name,
            overview: overviewText
        )

        let seasonCount = detail.number_of_seasons ?? seasons.count
        let episodeCount = detail.number_of_episodes ?? seasons.reduce(0) { $0 + $1.episodeCount }

        return IndexedMediaDraft(
            id: detail.id,
            mediaType: .tv,
            imdbID: imdbID,
            title: detail.name,
            originalTitle: Self.nonEmpty(detail.original_name) ?? detail.name,
            releaseYear: releaseYear,
            endYear: endYear,
            runtimeMinutes: avgRuntime,
            overview: overviewText,
            posterURL: detail.poster_path.map { "\(posterBase)\($0)" } ?? "",
            backdropURL: detail.backdrop_path.map { "\(backdropBase)\($0)" } ?? "",
            director: primaryCreatorLabel,
            creators: creators,
            imdbRating: genuineIMDb,
            imdbIsEstimated: false,
            tmdbRating: tmdbRating,
            tmdbRatingPercent: tmdbPercent,
            genres: genres,
            cast: Array(topCast),
            numberOfSeasons: seasonCount,
            numberOfEpisodes: episodeCount,
            seriesStatus: mappedStatus,
            seasons: seasons,
            trailerKey: trailerKey,
            streamingProviders: providers,
            magnetLinks: []
        )
    }

    // MARK: - Networking Helper
    private func performGET(
        path: String,
        queryItems: [URLQueryItem],
        apiKey: String
    ) async throws -> Data {
        var components = URLComponents(string: "\(baseURL)\(path)")
        var allItems = queryItems
        let isBearer = apiKey.count > 45
        if !isBearer {
            allItems.append(URLQueryItem(name: "api_key", value: apiKey))
        }
        components?.queryItems = allItems

        guard let url = components?.url else {
            throw TMDBServiceError.invalidURL
        }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if isBearer {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await Self.session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if http.statusCode == 401 {
                throw TMDBServiceError.unauthorized
            }
            throw TMDBServiceError.httpError(http.statusCode)
        }
        return data
    }

    private func fetchFallbackOverview(path: String, apiKey: String) async -> String {
        guard let data = try? await performGET(
            path: path,
            queryItems: [URLQueryItem(name: "language", value: "en-US")],
            apiKey: apiKey
        ),
        let dto = try? JSONDecoder().decode(TMDBOverviewOnlyDTO.self, from: data),
        let text = dto.overview?.trimmingCharacters(in: .whitespacesAndNewlines),
        !text.isEmpty else {
            return ""
        }
        return text
    }

    // MARK: - List Mapping & Relevance Ranking
    private func mapListItems(
        _ items: [TMDBMediaListItemDTO],
        forcedFilter: MediaTypeFilter,
        rankQuery: String? = nil
    ) -> [TMDBSearchHit] {
        var hits: [TMDBSearchHit] = []
        var seen = Set<String>()

        for item in items {
            let resolvedType: MediaType
            switch forcedFilter {
            case .movies:
                resolvedType = .movie
            case .series:
                resolvedType = .tv
            case .all:
                guard let rawType = item.media_type?.lowercased() else { continue }
                if rawType == "movie" {
                    resolvedType = .movie
                } else if rawType == "tv" {
                    resolvedType = .tv
                } else {
                    continue
                }
            }

            let displayTitle: String
            let origTitle: String
            let dateString: String?

            switch resolvedType {
            case .movie:
                displayTitle = Self.nonEmpty(item.title) ?? Self.nonEmpty(item.name) ?? ""
                origTitle = Self.nonEmpty(item.original_title) ?? Self.nonEmpty(item.original_name) ?? displayTitle
                dateString = item.release_date ?? item.first_air_date
            case .tv:
                displayTitle = Self.nonEmpty(item.name) ?? Self.nonEmpty(item.title) ?? ""
                origTitle = Self.nonEmpty(item.original_name) ?? Self.nonEmpty(item.original_title) ?? displayTitle
                dateString = item.first_air_date ?? item.release_date
            }

            guard !displayTitle.isEmpty else { continue }
            let key = Movie.libraryKey(type: resolvedType, tmdbID: item.id)
            guard seen.insert(key).inserted else { continue }

            let mappedGenres = (item.genre_ids ?? []).compactMap { Self.genreLookup[$0] }
            let voteCount = item.vote_count ?? 0
            let popularity = item.popularity ?? 0.0
            let validVoteAvg = voteCount > 0 ? (item.vote_average ?? 0.0) : 0.0

            hits.append(
                TMDBSearchHit(
                    tmdbID: item.id,
                    mediaType: resolvedType,
                    title: displayTitle,
                    originalTitle: origTitle,
                    releaseYear: Self.parseYear(from: dateString) ?? 0,
                    posterURL: item.poster_path.map { "\(posterBase)\($0)" } ?? "",
                    backdropURL: item.backdrop_path.map { "\(backdropBase)\($0)" } ?? "",
                    voteAverage: validVoteAvg,
                    voteCount: voteCount,
                    popularity: popularity,
                    overview: item.overview ?? "",
                    genreNames: mappedGenres
                )
            )

            if hits.count >= 30 { break }
        }

        if let rankQuery {
            let q = rankQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let scored: [(offset: Int, hit: TMDBSearchHit, score: Double)] = hits.enumerated().map { idx, hit in
                var score = 0.0
                let lowerTitle = hit.title.lowercased()
                let lowerOrig = hit.originalTitle.lowercased()
                if lowerTitle == q || lowerOrig == q {
                    score += 320
                } else if lowerTitle.hasPrefix(q) || lowerOrig.hasPrefix(q) {
                    score += 140
                }
                if !hit.posterURL.isEmpty {
                    score += 240
                }
                if hit.voteCount >= 25 {
                    score += 130
                } else if hit.voteCount > 0 {
                    score += 45
                } else {
                    score -= 90
                }
                score += min(120.0, sqrt(max(0.0, hit.popularity)) * 10.0)
                score -= Double(idx) * 4.0
                return (idx, hit, score)
            }
            return scored
                .sorted { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score > rhs.score }
                    return lhs.offset < rhs.offset
                }
                .prefix(24)
                .map { $0.hit }
        }

        return Array(hits.prefix(24))
    }

    // MARK: - Offline Fallbacks
    private func searchLocalFallback(query: String, filter: MediaTypeFilter) -> [TMDBSearchHit] {
        let q = query.lowercased()
        let pool = SampleMovies.fallbackCatalog.filter { filter.matches($0.mediaType) }
        let matches = pool.filter { draft in
            draft.title.lowercased().contains(q)
                || draft.originalTitle.lowercased().contains(q)
                || draft.director.lowercased().contains(q)
                || draft.creators.contains(where: { $0.lowercased().contains(q) })
                || draft.genres.contains(where: { $0.lowercased().contains(q) })
                || draft.cast.contains(where: { $0.lowercased().contains(q) })
        }
        return matches.prefix(24).map { Self.draftToHit($0) }
    }

    private func trendingLocalFallback(filter: MediaTypeFilter) -> [TMDBSearchHit] {
        SampleMovies.fallbackCatalog
            .filter { filter.matches($0.mediaType) }
            .prefix(24)
            .map { Self.draftToHit($0) }
    }

    private static func draftToHit(_ draft: IndexedMediaDraft) -> TMDBSearchHit {
        let score = draft.tmdbRating ?? (draft.tmdbRatingPercent.map { Double($0) / 10.0 } ?? 0.0)
        return TMDBSearchHit(
            tmdbID: draft.id,
            mediaType: draft.mediaType,
            title: draft.title,
            originalTitle: draft.originalTitle,
            releaseYear: draft.releaseYear,
            posterURL: draft.posterURL,
            backdropURL: draft.backdropURL,
            voteAverage: score,
            voteCount: score > 0 ? 1000 : 0,
            popularity: score > 0 ? 50.0 : 1.0,
            overview: draft.overview,
            genreNames: draft.genres
        )
    }

    // MARK: - Genuine IMDb Score Lookup (OMDb Only)
    private func fetchOptionalIMDbRating(imdbID: String?, omdbKey: String) async -> Double? {
        let cleanOMDb = omdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let imdbID, !imdbID.isEmpty, !cleanOMDb.isEmpty else { return nil }
        guard let url = URL(string: "https://www.omdbapi.com/?i=\(imdbID)&apikey=\(cleanOMDb)") else {
            return nil
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 3.0
        do {
            let (data, _) = try await Self.session.data(for: req)
            let dto = try JSONDecoder().decode(OMDbRatingDTO.self, from: data)
            if let str = dto.imdbRating, let val = Double(str), val > 0 {
                return val
            }
        } catch {
            return nil
        }
        return nil
    }

    // MARK: - Watch Providers Normalization (CH Priority)
    private func extractProviders(
        from container: TMDBWatchProvidersContainerDTO?,
        region: String
    ) -> [StreamingProvider] {
        guard let results = container?.results else { return [] }
        let regionData = results[region.uppercased()] ?? results["CH"]
        guard let regionData else { return [] }

        var seen = Set<String>()
        var output: [StreamingProvider] = []

        func appendList(_ items: [TMDBProviderItemDTO]?, type: StreamingProvider.AvailabilityType) {
            guard let items else { return }
            let sorted = items.sorted { ($0.display_priority ?? 999) < ($1.display_priority ?? 999) }
            for item in sorted {
                let normalizedName = Self.normalizeProviderName(item.provider_name)
                let dedupeKey = normalizedName.lowercased()
                guard seen.insert(dedupeKey).inserted else { continue }
                output.append(
                    StreamingProvider(
                        id: "\(item.provider_id)",
                        name: normalizedName,
                        logoURL: item.logo_path.map { "\(logoBase)\($0)" },
                        availabilityType: type
                    )
                )
            }
        }

        appendList(regionData.flatrate, type: .flatrate)
        appendList(regionData.free, type: .free)
        appendList(regionData.ads, type: .ads)
        appendList(regionData.rent, type: .rent)
        appendList(regionData.buy, type: .buy)

        return Array(output.prefix(8))
    }

    // MARK: - YouTube Trailer Extraction
    private func extractYouTubeTrailerKey(from container: TMDBVideosContainerDTO?) -> String? {
        guard let videos = container?.results, !videos.isEmpty else { return nil }
        let youtubeVideos = videos.filter { ($0.site ?? "").lowercased() == "youtube" && !$0.key.isEmpty }
        guard !youtubeVideos.isEmpty else { return nil }

        // Prefer Official Trailer -> any Trailer -> Teaser
        if let officialTrailer = youtubeVideos.first(where: {
            ($0.type ?? "").lowercased() == "trailer" && ($0.official == true)
        }) {
            return officialTrailer.key
        }
        if let anyTrailer = youtubeVideos.first(where: { ($0.type ?? "").lowercased() == "trailer" }) {
            return anyTrailer.key
        }
        if let teaser = youtubeVideos.first(where: { ($0.type ?? "").lowercased() == "teaser" }) {
            return teaser.key
        }
        return youtubeVideos.first?.key
    }

    // MARK: - Pure Static Helpers
    private static func cleanLanguage(_ language: String) -> String {
        let trimmed = language.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "de-CH" {
            return "de-DE"
        }
        return trimmed
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func parseYear(from dateString: String?) -> Int? {
        guard let dateString, dateString.count >= 4,
              let year = Int(dateString.prefix(4)), year > 1800 else {
            return nil
        }
        return year
    }

    private static func mapSeriesStatus(_ raw: String) -> String {
        switch raw {
        case "Returning Series":
            return "Laufend"
        case "Ended":
            return "Beendet"
        case "Canceled":
            return "Abgesetzt"
        case "In Production":
            return "In Produktion"
        case "Planned":
            return "Geplant"
        default:
            return raw
        }
    }

    static func normalizeProviderName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if lower.contains("netflix") { return "Netflix" }
        if lower.contains("amazon") || lower.contains("prime video") || lower == "prime" { return "Prime Video" }
        if lower.contains("disney") { return "Disney+" }
        if lower.contains("apple tv") { return "Apple TV+" }
        if lower.contains("blue tv") || lower == "blue" || lower.contains("swisscom") { return "blue TV" }
        if lower.contains("hbo") || lower == "max" || lower.hasPrefix("max ") { return "HBO Max" }
        if lower.contains("sky") || lower.contains("wow") { return "Sky/WOW" }
        if lower.contains("paramount") { return "Paramount+" }
        if lower.contains("rakuten") { return "Rakuten TV" }
        if lower.contains("canal+") || lower.contains("canal plus") { return "Canal+" }
        if lower.contains("mubi") { return "MUBI" }
        if lower.contains("crunchyroll") { return "Crunchyroll" }

        return trimmed
    }
}

// MARK: - Private TMDB & OMDb DTOs
private struct TMDBMediaListResponseDTO: Decodable {
    let results: [TMDBMediaListItemDTO]
}

private struct TMDBMediaListItemDTO: Decodable {
    let id: Int
    let media_type: String?
    // Movie fields
    let title: String?
    let original_title: String?
    let release_date: String?
    // TV fields
    let name: String?
    let original_name: String?
    let first_air_date: String?
    // Shared fields
    let poster_path: String?
    let backdrop_path: String?
    let vote_average: Double?
    let vote_count: Int?
    let popularity: Double?
    let overview: String?
    let genre_ids: [Int]?
}

private struct TMDBOverviewOnlyDTO: Decodable {
    let overview: String?
}

private struct TMDBMovieDetailDTO: Decodable {
    let id: Int
    let imdb_id: String?
    let title: String
    let original_title: String?
    let release_date: String?
    let runtime: Int?
    let overview: String?
    let poster_path: String?
    let backdrop_path: String?
    let vote_average: Double?
    let vote_count: Int?
    let genres: [TMDBGenreDTO]?
    let credits: TMDBCreditsDTO?
    let external_ids: TMDBExternalIDsDTO?
    let watchProviders: TMDBWatchProvidersContainerDTO?
    let videos: TMDBVideosContainerDTO?

    enum CodingKeys: String, CodingKey {
        case id, imdb_id, title, original_title, release_date, runtime
        case overview, poster_path, backdrop_path, vote_average, vote_count, genres
        case credits, external_ids, videos
        case watchProviders = "watch/providers"
    }
}

private struct TMDBTVDetailDTO: Decodable {
    let id: Int
    let name: String
    let original_name: String?
    let first_air_date: String?
    let last_air_date: String?
    let status: String?
    let episode_run_time: [Int]?
    let last_episode_to_air: TMDBEpisodeSummaryDTO?
    let number_of_seasons: Int?
    let number_of_episodes: Int?
    let overview: String?
    let poster_path: String?
    let backdrop_path: String?
    let vote_average: Double?
    let vote_count: Int?
    let created_by: [TMDBCreatorDTO]?
    let genres: [TMDBGenreDTO]?
    let seasons: [TMDBSeasonDTO]?
    let credits: TMDBCreditsDTO?
    let external_ids: TMDBExternalIDsDTO?
    let watchProviders: TMDBWatchProvidersContainerDTO?
    let videos: TMDBVideosContainerDTO?

    enum CodingKeys: String, CodingKey {
        case id, name, original_name, first_air_date, last_air_date, status
        case episode_run_time, last_episode_to_air, number_of_seasons, number_of_episodes
        case overview, poster_path, backdrop_path, vote_average, vote_count
        case created_by, genres, seasons, credits, external_ids, videos
        case watchProviders = "watch/providers"
    }
}

private struct TMDBEpisodeSummaryDTO: Decodable {
    let runtime: Int?
}

private struct TMDBCreatorDTO: Decodable {
    let id: Int?
    let name: String
}

private struct TMDBSeasonDTO: Decodable {
    let season_number: Int
    let name: String?
    let episode_count: Int?
    let air_date: String?
}

private struct TMDBGenreDTO: Decodable {
    let id: Int
    let name: String
}

private struct TMDBCreditsDTO: Decodable {
    let cast: [TMDBCastDTO]?
    let crew: [TMDBCrewDTO]?
}

private struct TMDBCastDTO: Decodable {
    let name: String
    let order: Int?
}

private struct TMDBCrewDTO: Decodable {
    let name: String
    let job: String
}

private struct TMDBExternalIDsDTO: Decodable {
    let imdb_id: String?
}

private struct TMDBWatchProvidersContainerDTO: Decodable {
    let results: [String: TMDBRegionProvidersDTO]?
}

private struct TMDBRegionProvidersDTO: Decodable {
    let flatrate: [TMDBProviderItemDTO]?
    let free: [TMDBProviderItemDTO]?
    let ads: [TMDBProviderItemDTO]?
    let rent: [TMDBProviderItemDTO]?
    let buy: [TMDBProviderItemDTO]?
}

private struct TMDBProviderItemDTO: Decodable {
    let provider_id: Int
    let provider_name: String
    let logo_path: String?
    let display_priority: Int?
}

private struct TMDBVideosContainerDTO: Decodable {
    let results: [TMDBVideoItemDTO]?
}

private struct TMDBVideoItemDTO: Decodable {
    let key: String
    let site: String?
    let type: String?
    let official: Bool?
}

private struct OMDbRatingDTO: Decodable {
    let imdbRating: String?
}
