import Foundation

struct TMDBSearchHit: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var posterURL: String
    var voteAverage: Double
    var overview: String
}

enum TMDBServiceError: LocalizedError {
    case invalidURL
    case unauthorized
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Ungültige TMDB-Anfrage."
        case .unauthorized:
            return "TMDB API-Key ungültig (401). Bitte in den Einstellungen prüfen."
        case .httpError(let code):
            return "TMDB Serverfehler (HTTP \(code))."
        }
    }
}

struct TMDBService: Sendable {
    private let baseURL = "https://api.themoviedb.org/3"
    private let posterBase = "https://image.tmdb.org/t/p/w500"
    private let backdropBase = "https://image.tmdb.org/t/p/w780"
    private let logoBase = "https://image.tmdb.org/t/p/w92"

    private var session: URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8
        return URLSession(configuration: config)
    }

    // MARK: - Fast Search (Live Auto-Index Entry Point)
    func searchMovies(
        query: String,
        apiKey: String,
        language: String = "de-CH"
    ) async throws -> [TMDBSearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            return searchLocalFallback(query: trimmed)
        }

        var components = URLComponents(string: "\(baseURL)/search/movie")
        var items = [
            URLQueryItem(name: "query", value: trimmed),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "page", value: "1")
        ]
        let isBearer = cleanKey.count > 45
        if !isBearer {
            items.append(URLQueryItem(name: "api_key", value: cleanKey))
        }
        components?.queryItems = items

        guard let url = components?.url else { throw TMDBServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if isBearer {
            request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if http.statusCode == 401 { throw TMDBServiceError.unauthorized }
            throw TMDBServiceError.httpError(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(TMDBSearchResponseDTO.self, from: data)
        return decoded.results.prefix(10).map { item in
            let year = Self.parseYear(from: item.release_date)
            return TMDBSearchHit(
                id: item.id,
                title: item.title,
                originalTitle: item.original_title ?? item.title,
                releaseYear: year,
                posterURL: item.poster_path.map { "\(posterBase)\($0)" } ?? "",
                voteAverage: item.vote_average ?? 0,
                overview: item.overview ?? ""
            )
        }
    }

    // MARK: - Single-Call Full Details + Credits + Watch Providers (CH) + External IDs
    func fetchCompleteMovie(
        tmdbID: Int,
        apiKey: String,
        omdbKey: String = "",
        region: String = "CH",
        language: String = "de-CH"
    ) async throws -> IndexedMovieDraft {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            if let fallback = SampleMovies.fallbackCatalog.first(where: { $0.id == tmdbID }) {
                return fallback
            }
            return SampleMovies.fallbackCatalog[0]
        }

        var components = URLComponents(string: "\(baseURL)/movie/\(tmdbID)")
        var items = [
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "append_to_response", value: "credits,watch/providers,external_ids")
        ]
        let isBearer = cleanKey.count > 45
        if !isBearer {
            items.append(URLQueryItem(name: "api_key", value: cleanKey))
        }
        components?.queryItems = items

        guard let url = components?.url else { throw TMDBServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if isBearer {
            request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if http.statusCode == 401 { throw TMDBServiceError.unauthorized }
            throw TMDBServiceError.httpError(http.statusCode)
        }

        let detail = try JSONDecoder().decode(TMDBMovieDetailDTO.self, from: data)
        let year = Self.parseYear(from: detail.release_date)
        let voteAvg = detail.vote_average ?? 0.0
        let tmdbPercent = voteAvg > 0 ? Int((voteAvg * 10.0).rounded()) : nil
        let imdbID = detail.external_ids?.imdb_id ?? detail.imdb_id

        // Optional exact IMDb score lookup via OMDb if configured
        let exactIMDb = await fetchOptionalIMDbRating(imdbID: imdbID, omdbKey: omdbKey)
        let effectiveTenPoint = exactIMDb ?? (voteAvg > 0 ? voteAvg : 8.0)
        let fiveStar = ((effectiveTenPoint / 2.0) * 10.0).rounded() / 10.0

        let director = detail.credits?.crew
            .first(where: { $0.job.lowercased() == "director" })?.name ?? ""
        let topCast = (detail.credits?.cast ?? [])
            .sorted(by: { ($0.order ?? 999) < ($1.order ?? 999) })
            .prefix(3)
            .map(\.name)

        let providers = extractProviders(from: detail.watchProviders, region: region)

        // If German overview is empty on TMDB, keep clean fallback
        let overviewText = (detail.overview?.isEmpty == false)
            ? detail.overview!
            : "Keine deutsche Beschreibung auf TMDB hinterlegt."

        return IndexedMovieDraft(
            id: detail.id,
            imdbID: imdbID,
            title: detail.title,
            originalTitle: detail.original_title ?? detail.title,
            releaseYear: year,
            runtimeMinutes: detail.runtime ?? 120,
            overview: overviewText,
            posterURL: detail.poster_path.map { "\(posterBase)\($0)" } ?? "",
            backdropURL: detail.backdrop_path.map { "\(backdropBase)\($0)" } ?? "",
            director: director,
            imdbRating: exactIMDb ?? (voteAvg > 0 ? (voteAvg * 10).rounded() / 10 : nil),
            tmdbRatingPercent: tmdbPercent,
            communityFiveStarScore: min(5.0, max(0.5, fiveStar)),
            genres: (detail.genres ?? []).map(\.name),
            cast: Array(topCast),
            streamingProviders: providers,
            magnetLinks: []
        )
    }

    // MARK: - Helpers
    private func searchLocalFallback(query: String) -> [TMDBSearchHit] {
        let q = query.lowercased()
        let matches = SampleMovies.fallbackCatalog.filter {
            $0.title.lowercased().contains(q)
                || $0.originalTitle.lowercased().contains(q)
                || $0.director.lowercased().contains(q)
                || $0.genres.contains(where: { $0.lowercased().contains(q) })
        }
        let source = matches.isEmpty ? SampleMovies.fallbackCatalog : matches
        return source.map { draft in
            TMDBSearchHit(
                id: draft.id,
                title: draft.title,
                originalTitle: draft.originalTitle,
                releaseYear: draft.releaseYear,
                posterURL: draft.posterURL,
                voteAverage: (draft.imdbRating ?? (draft.communityFiveStarScore * 2.0)),
                overview: draft.overview
            )
        }
    }

    private func extractProviders(
        from container: TMDBWatchProvidersContainerDTO?,
        region: String
    ) -> [StreamingProvider] {
        guard let results = container?.results else { return [] }
        let regionData = results[region.uppercased()] ?? results["CH"] ?? results["DE"]
        guard let regionData else { return [] }

        var seen = Set<String>()
        var output: [StreamingProvider] = []

        func appendList(_ items: [TMDBProviderItemDTO]?, type: StreamingProvider.AvailabilityType) {
            guard let items else { return }
            let sorted = items.sorted { ($0.display_priority ?? 999) < ($1.display_priority ?? 999) }
            for item in sorted {
                let normalizedName = Self.normalizeProviderName(item.provider_name)
                guard !seen.contains(normalizedName.lowercased()) else { continue }
                seen.insert(normalizedName.lowercased())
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
        appendList(regionData.rent, type: .rent)
        appendList(regionData.buy, type: .buy)

        return Array(output.prefix(5))
    }

    private func fetchOptionalIMDbRating(imdbID: String?, omdbKey: String) async -> Double? {
        let cleanOMDb = omdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let imdbID, !imdbID.isEmpty, !cleanOMDb.isEmpty else { return nil }
        guard let url = URL(string: "https://www.omdbapi.com/?i=\(imdbID)&apikey=\(cleanOMDb)") else {
            return nil
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 2.5
        do {
            let (data, _) = try await session.data(for: req)
            let dto = try JSONDecoder().decode(OMDbRatingDTO.self, from: data)
            if let str = dto.imdbRating, let val = Double(str), val > 0 {
                return val
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func parseYear(from dateString: String?) -> Int {
        guard let dateString, dateString.count >= 4,
              let year = Int(dateString.prefix(4)) else {
            return Calendar.current.component(.year, from: .now)
        }
        return year
    }

    private static func normalizeProviderName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("amazon") || lower.contains("prime") { return "Prime Video" }
        if lower.contains("netflix") { return "Netflix" }
        if lower.contains("apple tv") { return "Apple TV+" }
        if lower.contains("disney") { return "Disney+" }
        if lower.contains("sky") || lower.contains("wow") || lower.contains("blue tv") {
            return lower.contains("blue") ? "blue TV" : "Sky/WOW"
        }
        if lower.contains("paramount") { return "Paramount+" }
        return raw
    }
}

// MARK: - Private TMDB & OMDb DTOs
private struct TMDBSearchResponseDTO: Decodable {
    let results: [TMDBSearchItemDTO]
}

private struct TMDBSearchItemDTO: Decodable {
    let id: Int
    let title: String
    let original_title: String?
    let release_date: String?
    let poster_path: String?
    let vote_average: Double?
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
    let genres: [TMDBGenreDTO]?
    let credits: TMDBCreditsDTO?
    let external_ids: TMDBExternalIDsDTO?
    let watchProviders: TMDBWatchProvidersContainerDTO?

    enum CodingKeys: String, CodingKey {
        case id, imdb_id, title, original_title, release_date, runtime
        case overview, poster_path, backdrop_path, vote_average, genres
        case credits, external_ids
        case watchProviders = "watch/providers"
    }
}

private struct TMDBGenreDTO: Decodable {
    let id: Int
    let name: String
}

private struct TMDBCreditsDTO: Decodable {
    let cast: [TMDBCastDTO]
    let crew: [TMDBCrewDTO]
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
    let rent: [TMDBProviderItemDTO]?
    let buy: [TMDBProviderItemDTO]?
}

private struct TMDBProviderItemDTO: Decodable {
    let provider_id: Int
    let provider_name: String
    let logo_path: String?
    let display_priority: Int?
}

private struct OMDbRatingDTO: Decodable {
    let imdbRating: String?
}
