import Foundation
import SwiftData

// MARK: - Rich Auto-Indexed Media Draft (Movies & TV Series)
struct IndexedMediaDraft: Codable, Hashable, Sendable, Identifiable {
    var id: Int // TMDB ID
    var mediaType: MediaType
    var imdbID: String?
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var endYear: Int?
    var runtimeMinutes: Int
    var overview: String
    var posterURL: String
    var backdropURL: String
    var director: String
    var creators: [String]
    var imdbRating: Double?
    var imdbIsEstimated: Bool
    var tmdbRating: Double?
    var tmdbRatingPercent: Int?
    var genres: [String]
    var cast: [String]
    var numberOfSeasons: Int
    var numberOfEpisodes: Int
    var seriesStatus: String
    var seasons: [SeasonInfo]
    var trailerKey: String?
    var streamingProviders: [StreamingProvider]
    var magnetLinks: [MagnetLinkItem]

    init(
        id: Int,
        mediaType: MediaType = .movie,
        imdbID: String? = nil,
        title: String,
        originalTitle: String = "",
        releaseYear: Int,
        endYear: Int? = nil,
        runtimeMinutes: Int = 0,
        overview: String = "",
        posterURL: String = "",
        backdropURL: String = "",
        director: String = "",
        creators: [String] = [],
        imdbRating: Double? = nil,
        imdbIsEstimated: Bool = false,
        tmdbRating: Double? = nil,
        tmdbRatingPercent: Int? = nil,
        genres: [String] = [],
        cast: [String] = [],
        numberOfSeasons: Int = 0,
        numberOfEpisodes: Int = 0,
        seriesStatus: String = "",
        seasons: [SeasonInfo] = [],
        trailerKey: String? = nil,
        streamingProviders: [StreamingProvider] = [],
        magnetLinks: [MagnetLinkItem] = []
    ) {
        self.id = id
        self.mediaType = mediaType
        self.imdbID = imdbID
        self.title = title
        self.originalTitle = originalTitle.isEmpty ? title : originalTitle
        self.releaseYear = releaseYear
        self.endYear = endYear
        self.runtimeMinutes = runtimeMinutes
        self.overview = overview
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.director = director
        self.creators = creators
        self.imdbRating = imdbRating
        self.imdbIsEstimated = imdbIsEstimated
        self.tmdbRating = tmdbRating ?? tmdbRatingPercent.map { Double($0) / 10.0 }
        self.tmdbRatingPercent = tmdbRatingPercent
        self.genres = genres
        self.cast = cast
        self.numberOfSeasons = numberOfSeasons
        self.numberOfEpisodes = numberOfEpisodes
        self.seriesStatus = seriesStatus
        self.seasons = seasons
        self.trailerKey = trailerKey
        self.streamingProviders = streamingProviders
        self.magnetLinks = magnetLinks
    }

    var libraryKey: String {
        Movie.libraryKey(type: mediaType, tmdbID: id)
    }

    func toMovie(
        isWatchlist: Bool = true,
        isWatched: Bool = false,
        watchedDate: Date? = nil,
        userRating: Double? = nil,
        userComment: String = "",
        isFavorite: Bool = false
    ) -> Movie {
        let resolvedProviders = streamingProviders.map { p in
            var copy = p
            if copy.logoURL == nil || copy.logoURL?.isEmpty == true {
                copy.logoURL = AppTheme.defaultProviderLogoURL(for: copy.name)
            }
            return copy
        }
        let movie = Movie(
            mediaType: mediaType,
            tmdbID: id > 0 ? id : nil,
            imdbID: imdbID,
            title: title,
            originalTitle: originalTitle,
            releaseYear: releaseYear,
            runtimeMinutes: runtimeMinutes,
            overview: overview,
            posterURL: posterURL,
            backdropURL: backdropURL,
            director: director,
            imdbRating: imdbIsEstimated ? nil : imdbRating,
            imdbIsEstimated: false,
            tmdbRating: tmdbRating ?? (imdbIsEstimated ? imdbRating : nil),
            tmdbRatingPercent: tmdbRatingPercent,
            genres: genres,
            cast: cast,
            streamingProviders: resolvedProviders,
            magnetLinks: magnetLinks,
            isWatchlist: isWatchlist,
            isWatched: isWatched,
            watchedDate: watchedDate,
            userRating: userRating,
            userComment: userComment,
            isFavorite: isFavorite
        )
        movie.endYear = endYear
        movie.creators = creators
        movie.numberOfSeasons = numberOfSeasons
        movie.numberOfEpisodes = numberOfEpisodes
        movie.seriesStatus = seriesStatus
        movie.seasons = seasons
        movie.trailerKey = trailerKey
        return movie
    }

    /// Updates metadata on an existing persistent `Movie` without overwriting user tracking state; preserves manual magnet links.
    func apply(to movie: Movie) {
        movie.mediaType = mediaType
        if id > 0 {
            movie.tmdbID = id
        }
        if let imdbID, !imdbID.isEmpty {
            movie.imdbID = imdbID
        }
        if !title.isEmpty {
            movie.title = title
        }
        if !originalTitle.isEmpty {
            movie.originalTitle = originalTitle
        }
        if releaseYear > 0 {
            movie.releaseYear = releaseYear
        }
        if let endYear {
            movie.endYear = endYear
        }
        if runtimeMinutes > 0 {
            movie.runtimeMinutes = runtimeMinutes
        }
        if !overview.isEmpty {
            movie.overview = overview
        }
        if !posterURL.isEmpty {
            movie.posterURL = posterURL
        }
        if !backdropURL.isEmpty {
            movie.backdropURL = backdropURL
        }
        if !director.isEmpty {
            movie.director = director
        }
        if !creators.isEmpty {
            movie.creators = creators
        }
        if !imdbIsEstimated, let imdbRating, imdbRating > 0 {
            movie.imdbRating = imdbRating
            movie.imdbIsEstimated = false
        }
        if let tmdbRating, tmdbRating > 0 {
            movie.tmdbRating = tmdbRating
        }
        if let tmdbRatingPercent {
            movie.tmdbRatingPercent = tmdbRatingPercent
        }
        if !genres.isEmpty {
            movie.genres = genres
        }
        if !cast.isEmpty {
            movie.cast = cast
        }
        if mediaType == .tv {
            if numberOfSeasons > 0 {
                movie.numberOfSeasons = numberOfSeasons
            }
            if numberOfEpisodes > 0 {
                movie.numberOfEpisodes = numberOfEpisodes
            }
            if !seriesStatus.isEmpty {
                movie.seriesStatus = seriesStatus
            }
            if !seasons.isEmpty {
                movie.seasons = seasons
            }
        }
        if let trailerKey, !trailerKey.isEmpty {
            movie.trailerKey = trailerKey
        }
        if !streamingProviders.isEmpty {
            movie.streamingProviders = streamingProviders.map { p in
                var copy = p
                if copy.logoURL == nil || copy.logoURL?.isEmpty == true {
                    copy.logoURL = AppTheme.defaultProviderLogoURL(for: copy.name)
                }
                return copy
            }
        }

        // Merge magnet links while preserving user-added manual magnet links
        let existingManual = movie.magnetLinks.filter { $0.addedManually == true }
        if !magnetLinks.isEmpty {
            var merged: [MagnetLinkItem] = existingManual
            var seenKeys = Set(existingManual.map { ($0.infoHash ?? $0.id).lowercased() })
            for incoming in magnetLinks where incoming.isValidMagnet {
                let key = (incoming.infoHash ?? incoming.id).lowercased()
                if seenKeys.insert(key).inserted {
                    merged.append(incoming)
                }
            }
            movie.magnetLinks = merged
        }
    }
}

// MARK: - Sample Movies, Offline Catalog & Migrations
enum SampleMovies {
    // MARK: - Legacy Migration (v1 5-star -> v2 10-point, v2 estimated IMDb -> honest tmdbRating, fast filter keys)
    @MainActor
    static func migrateLegacyRatingsIfNeeded(context: ModelContext) {
        let descriptor = FetchDescriptor<Movie>()
        guard let allMovies = try? context.fetch(descriptor), !allMovies.isEmpty else { return }

        var didMutate = false
        for movie in allMovies {
            if movie.ratingScaleVersion < 2 {
                if let legacyRating = movie.userRating {
                    movie.userRating = RatingFormatter.snap(legacyRating * 2.0)
                }
                movie.ratingScaleVersion = 2
                didMutate = true
            }

            // Fix legacy estimated IMDb scores so they display honestly as TMDB ratings instead
            if movie.imdbIsEstimated {
                if movie.tmdbRating == nil, let est = movie.imdbRating, est > 0 {
                    movie.tmdbRating = est
                }
                movie.imdbRating = nil
                movie.imdbIsEstimated = false
                didMutate = true
            }

            // Backfill missing provider logo URLs with official TMDB w154 logos
            let currentProviders = movie.streamingProviders
            if currentProviders.contains(where: { $0.logoURL == nil || $0.logoURL?.isEmpty == true }) {
                let enriched = currentProviders.map { p -> StreamingProvider in
                    var copy = p
                    if copy.logoURL == nil || copy.logoURL?.isEmpty == true {
                        copy.logoURL = AppTheme.defaultProviderLogoURL(for: copy.name)
                    }
                    return copy
                }
                movie.streamingProviders = enriched
                didMutate = true
            }

            if movie.genreKey.isEmpty {
                let decodedGenres = (try? JSONDecoder().decode([String].self, from: movie.genresData)) ?? []
                if !decodedGenres.isEmpty {
                    movie.genres = decodedGenres
                    didMutate = true
                }
            }

            if movie.providerKey.isEmpty {
                let providers = movie.streamingProviders
                let streamingNames = Movie.uniqueStreamingNames(providers)
                if !streamingNames.isEmpty {
                    movie.providerKey = Movie.makeKey(streamingNames)
                    movie.hasStreaming = true
                    didMutate = true
                }
            }
        }

        if didMutate {
            try? context.save()
        }
    }

    // MARK: - Initial Seed Data (First Launch)
    @MainActor
    static func seedIfNeeded(context: ModelContext, settings: AppSettings) {
        migrateLegacyRatingsIfNeeded(context: context)
        guard !settings.hasSeededInitialCatalog else { return }

        // Avoid duplicating if store already contains entries
        let existingCount = (try? context.fetchCount(FetchDescriptor<Movie>())) ?? 0
        guard existingCount == 0 else {
            settings.hasSeededInitialCatalog = true
            return
        }

        let cal = Calendar.current
        let now = Date.now
        let daysAgo: (Int) -> Date = { days in
            cal.date(byAdding: .day, value: -days, to: now) ?? now
        }

        func draft(tmdbID: Int, type: MediaType) -> IndexedMediaDraft? {
            fallbackCatalog.first { $0.id == tmdbID && $0.mediaType == type }
        }

        var starter: [Movie] = []

        if let dune2 = draft(tmdbID: 693134, type: .movie) {
            let m = dune2.toMovie(
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(9),
                userRating: 9.5,
                userComment: "Bildgewaltiges Sci-Fi-Meisterwerk im IMAX!",
                isFavorite: true
            )
            m.addedAt = daysAgo(12)
            starter.append(m)
        }

        if let oppenheimer = draft(tmdbID: 872585, type: .movie) {
            let m = oppenheimer.toMovie(
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(21),
                userRating: 9.0,
                userComment: "Überragender Soundtrack und Schnitt.",
                isFavorite: true
            )
            m.addedAt = daysAgo(24)
            starter.append(m)
        }

        if let severance = draft(tmdbID: 95396, type: .tv) {
            let m = severance.toMovie(
                isWatchlist: true,
                isWatched: false,
                userComment: "Staffel 2 steht an"
            )
            m.watchedSeasons = [1]
            m.isFavorite = true
            m.addedAt = daysAgo(6)
            starter.append(m)
        }

        if let interstellar = draft(tmdbID: 157336, type: .movie) {
            let m = interstellar.toMovie(
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(32),
                userRating: 10.0,
                userComment: "Zeitloser Lieblingsfilm.",
                isFavorite: true
            )
            m.isRewatch = true
            m.addedAt = daysAgo(45)
            starter.append(m)
        }

        if let breakingBad = draft(tmdbID: 1396, type: .tv) {
            let m = breakingBad.toMovie(
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(40),
                userRating: 9.5,
                userComment: "Von Anfang bis Ende perfekt erzählt.",
                isFavorite: true
            )
            m.watchedSeasons = [1, 2, 3, 4, 5]
            m.addedAt = daysAgo(52)
            starter.append(m)
        }

        if let bladeRunner = draft(tmdbID: 335984, type: .movie) {
            let m = bladeRunner.toMovie(
                isWatchlist: true,
                isWatched: false
            )
            m.addedAt = daysAgo(15)
            starter.append(m)
        }

        if let batman = draft(tmdbID: 414906, type: .movie) {
            let m = batman.toMovie(
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(28),
                userRating: 8.5,
                userComment: "Düsterer Noir-Krimi mit starker Kamera."
            )
            m.addedAt = daysAgo(30)
            starter.append(m)
        }

        if let parasite = draft(tmdbID: 496243, type: .movie) {
            let m = parasite.toMovie(
                isWatchlist: true,
                isWatched: false
            )
            m.addedAt = daysAgo(18)
            starter.append(m)
        }

        for item in starter {
            item.lastIndexedAt = now
            context.insert(item)
        }
        try? context.save()
        settings.hasSeededInitialCatalog = true
    }

    // MARK: - Rich Offline / Demo Catalog (Movies & TV Series with CH Streaming Providers)
    static let fallbackCatalog: [IndexedMediaDraft] = [
        // 1. Dune: Part Two (Movie)
        IndexedMediaDraft(
            id: 693134,
            mediaType: .movie,
            imdbID: "tt15239678",
            title: "Dune: Part Two",
            originalTitle: "Dune: Part Two",
            releaseYear: 2024,
            runtimeMinutes: 166,
            overview: "Paul Atreides schliesst sich Chani und den Fremen auf Arrakis an, um Rache an den Verschwörern zu nehmen, die seine Familie vernichtet haben – und steht vor einer Entscheidung zwischen der Liebe seines Lebens und dem Schicksal des Universums.",
            posterURL: "https://image.tmdb.org/t/p/w500/1b8R8l88Qje9dn9OE8PY05Nxl1X.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/xOMo8BRK7PfcJv9JCnx7s5hj0PX.jpg",
            director: "Denis Villeneuve",
            imdbRating: 8.5,
            imdbIsEstimated: false,
            tmdbRatingPercent: 83,
            genres: ["Sci-Fi", "Abenteuer", "Drama"],
            cast: ["Timothée Chalamet", "Zendaya", "Rebecca Ferguson", "Javier Bardem", "Austin Butler"],
            trailerKey: "Way9Dexny3w",
            streamingProviders: [
                StreamingProvider(id: "sky-ch", name: "Sky/WOW", availabilityType: .flatrate),
                StreamingProvider(id: "hbomax", name: "HBO Max", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: [
                MagnetLinkItem(
                    id: "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678",
                    title: "Dune.Part.Two.2024.IMAX.2160p.UHD.BluRay.REMUX.DV.HDR10+.HEVC.TrueHD.7.1.Atmos.MULTI.GERMAN-GROUP",
                    magnetURI: "magnet:?xt=urn:btih:a1b2c3d4e5f60718293a4b5c6d7e8f9012345678&dn=Dune.Part.Two.2024.IMAX.2160p.UHD.BluRay.REMUX.DV.HDR10%2B.HEVC.TrueHD.7.1.Atmos.MULTI.GERMAN",
                    quality: "4K UHD",
                    sizeFormatted: "64.8 GB",
                    seeders: 184,
                    sourceName: "Torznab",
                    peers: 22,
                    sizeBytes: 69_578_470_195
                ),
                MagnetLinkItem(
                    id: "b2c3d4e5f60718293a4b5c6d7e8f901234567891",
                    title: "Dune.Part.Two.2024.2160p.WEB-DL.DDP5.1.Atmos.DV.HDR10.HEVC.GERMAN.DL",
                    magnetURI: "magnet:?xt=urn:btih:b2c3d4e5f60718293a4b5c6d7e8f901234567891&dn=Dune.Part.Two.2024.2160p.WEB-DL.DDP5.1.Atmos.DV.HDR10.HEVC.GERMAN.DL",
                    quality: "4K UHD",
                    sizeFormatted: "24.2 GB",
                    seeders: 312,
                    sourceName: "Torznab",
                    peers: 39,
                    sizeBytes: 25_984_552_140
                ),
                MagnetLinkItem(
                    id: "c3d4e5f60718293a4b5c6d7e8f90123456789102",
                    title: "Dune.Part.Two.2024.1080p.BluRay.x265.DTS-HD.MA.5.1.GERMAN",
                    magnetURI: "magnet:?xt=urn:btih:c3d4e5f60718293a4b5c6d7e8f90123456789102&dn=Dune.Part.Two.2024.1080p.BluRay.x265.DTS-HD.MA.5.1.GERMAN",
                    quality: "1080p",
                    sizeFormatted: "9.4 GB",
                    seeders: 245,
                    sourceName: "Torznab",
                    peers: 15,
                    sizeBytes: 10_093_173_145
                )
            ]
        ),

        // 2. Oppenheimer (Movie)
        IndexedMediaDraft(
            id: 872585,
            mediaType: .movie,
            imdbID: "tt15398776",
            title: "Oppenheimer",
            originalTitle: "Oppenheimer",
            releaseYear: 2023,
            runtimeMinutes: 181,
            overview: "Die Geschichte des theoretischen Physikers J. Robert Oppenheimer und seiner entscheidenden Rolle als Leiter des Manhattan-Projekts bei der Entwicklung der ersten Atombombe.",
            posterURL: "https://image.tmdb.org/t/p/w500/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/fm6KqXpk3M2HVveHwCrBSSBaO0V.jpg",
            director: "Christopher Nolan",
            imdbRating: 8.3,
            imdbIsEstimated: false,
            tmdbRatingPercent: 81,
            genres: ["Drama", "Historie", "Thriller"],
            cast: ["Cillian Murphy", "Emily Blunt", "Matt Damon", "Robert Downey Jr.", "Florence Pugh"],
            trailerKey: "uYPbbksJxIg",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "sky-ch", name: "Sky/WOW", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .rent),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .buy)
            ],
            magnetLinks: [
                MagnetLinkItem(
                    id: "d4e5f60718293a4b5c6d7e8f9012345678910213",
                    title: "Oppenheimer.2023.IMAX.2160p.UHD.BluRay.REMUX.HDR10.HEVC.DTS-HD.MA.5.1.MULTI",
                    magnetURI: "magnet:?xt=urn:btih:d4e5f60718293a4b5c6d7e8f9012345678910213&dn=Oppenheimer.2023.IMAX.2160p.UHD.BluRay.REMUX.HDR10.HEVC.DTS-HD.MA.5.1.MULTI",
                    quality: "4K UHD",
                    sizeFormatted: "72.4 GB",
                    seeders: 162,
                    sourceName: "Torznab",
                    peers: 14,
                    sizeBytes: 77_738_908_057
                )
            ]
        ),

        // 3. Interstellar (Movie)
        IndexedMediaDraft(
            id: 157336,
            mediaType: .movie,
            imdbID: "tt0816692",
            title: "Interstellar",
            originalTitle: "Interstellar",
            releaseYear: 2014,
            runtimeMinutes: 169,
            overview: "Als die Erde unbewohnbar zu werden droht, reist ein Team von Astronauten um den ehemaligen Piloten Cooper durch ein neu entdecktes Wurmloch nahe dem Saturn, um eine neue Heimat für die Menschheit zu finden.",
            posterURL: "https://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/xJHokMbljvjADYdit5fK5VQsXEG.jpg",
            director: "Christopher Nolan",
            imdbRating: 8.7,
            imdbIsEstimated: false,
            tmdbRatingPercent: 84,
            genres: ["Sci-Fi", "Drama", "Abenteuer"],
            cast: ["Matthew McConaughey", "Anne Hathaway", "Jessica Chastain", "Michael Caine"],
            trailerKey: "zSWdZVtXT7E",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "paramount", name: "Paramount+", availabilityType: .flatrate),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),

        // 4. Blade Runner 2049 (Movie)
        IndexedMediaDraft(
            id: 335984,
            mediaType: .movie,
            imdbID: "tt1856101",
            title: "Blade Runner 2049",
            originalTitle: "Blade Runner 2049",
            releaseYear: 2017,
            runtimeMinutes: 164,
            overview: "Dreissig Jahre nach den Ereignissen des ersten Films stösst der junge Blade Runner K des LAPD auf ein tief vergrabenes Geheimnis, das ihn auf die Spur des verschollenen Rick Deckard führt.",
            posterURL: "https://image.tmdb.org/t/p/w500/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/ilRyazdMJwN05exqhwK4tMKBYZs.jpg",
            director: "Denis Villeneuve",
            imdbRating: 8.0,
            imdbIsEstimated: false,
            tmdbRatingPercent: 76,
            genres: ["Sci-Fi", "Drama", "Mystery"],
            cast: ["Ryan Gosling", "Harrison Ford", "Ana de Armas", "Sylvia Hoeks"],
            trailerKey: "gCcx85zbxz4",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),

        // 5. The Batman (Movie)
        IndexedMediaDraft(
            id: 414906,
            mediaType: .movie,
            imdbID: "tt1877830",
            title: "The Batman",
            originalTitle: "The Batman",
            releaseYear: 2022,
            runtimeMinutes: 176,
            overview: "In seinem zweiten Jahr der Verbrechensbekämpfung deckt Batman tiefgreifende Korruption in Gotham City auf, während er den rätselhaften Serienmörder Riddler jagt.",
            posterURL: "https://image.tmdb.org/t/p/w500/74xTEgt7R36Fpooo50r9T25onhq.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/b0PlSFdDwbyK0cf5RxwDpaOJQvQ.jpg",
            director: "Matt Reeves",
            imdbRating: 7.8,
            imdbIsEstimated: false,
            tmdbRatingPercent: 77,
            genres: ["Krimi", "Mystery", "Thriller"],
            cast: ["Robert Pattinson", "Zoë Kravitz", "Paul Dano", "Jeffrey Wright", "Colin Farrell"],
            trailerKey: "mqqft2x_Aa4",
            streamingProviders: [
                StreamingProvider(id: "hbomax", name: "HBO Max", availabilityType: .flatrate),
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent)
            ],
            magnetLinks: []
        ),

        // 6. Parasite (Movie)
        IndexedMediaDraft(
            id: 496243,
            mediaType: .movie,
            imdbID: "tt6751668",
            title: "Parasite",
            originalTitle: "Gisaengchung",
            releaseYear: 2019,
            runtimeMinutes: 133,
            overview: "Die arbeitslose Familie Kim schleicht sich mit Einfallsreichtum nach und nach in den luxuriösen Haushalt der wohlhabenden Familie Park ein – mit unvorhersehbaren Folgen.",
            posterURL: "https://image.tmdb.org/t/p/w500/7IiTTgloJzvGI1TAYymCfbfl3vT.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/TU9NIjwzjoKPwQHoHshkFcQUCG.jpg",
            director: "Bong Joon-ho",
            imdbRating: 8.5,
            imdbIsEstimated: false,
            tmdbRatingPercent: 85,
            genres: ["Thriller", "Komödie", "Drama"],
            cast: ["Song Kang-ho", "Lee Sun-kyun", "Cho Yeo-jeong", "Choi Woo-shik", "Park So-dam"],
            trailerKey: "5xH0HfJHsaY",
            streamingProviders: [
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),

        // 7. Gladiator II (Movie)
        IndexedMediaDraft(
            id: 558449,
            mediaType: .movie,
            imdbID: "tt9218128",
            title: "Gladiator II",
            originalTitle: "Gladiator II",
            releaseYear: 2024,
            runtimeMinutes: 148,
            overview: "Jahre nachdem er den Tod des verehrten Helden Maximus miterlebt hat, wird Lucius gezwungen, das Kolosseum zu betreten, nachdem seine Heimat von den tyrannischen Kaisern Roms erobert wurde.",
            posterURL: "https://image.tmdb.org/t/p/w500/2cxhvwyEwRlysAmRH4iodkvo0z5.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/euYIwmwkmz95mnXvufEmbL6ovhZ.jpg",
            director: "Ridley Scott",
            imdbRating: 6.7,
            imdbIsEstimated: false,
            tmdbRatingPercent: 68,
            genres: ["Action", "Abenteuer", "Historie"],
            cast: ["Paul Mescal", "Pedro Pascal", "Denzel Washington", "Connie Nielsen"],
            trailerKey: "4rgYUipGJNo",
            streamingProviders: [
                StreamingProvider(id: "paramount", name: "Paramount+", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),

        // 8. Spider-Man: Across the Spider-Verse (Movie)
        IndexedMediaDraft(
            id: 569094,
            mediaType: .movie,
            imdbID: "tt9362722",
            title: "Spider-Man: Across the Spider-Verse",
            originalTitle: "Spider-Man: Across the Spider-Verse",
            releaseYear: 2023,
            runtimeMinutes: 140,
            overview: "Miles Morales katapultiert sich durch das Multiversum und trifft auf ein Elite-Team von Spider-Menschen, das dessen Existenz um jeden Preis schützen soll.",
            posterURL: "https://image.tmdb.org/t/p/w500/8Vt6mWEReuy4Of61Lnj5Xj704m8.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/4HodYYKEIsGOdinkGi2Ucz6X9i0.jpg",
            director: "Joaquim Dos Santos",
            imdbRating: 8.6,
            imdbIsEstimated: false,
            tmdbRatingPercent: 84,
            genres: ["Animation", "Action", "Sci-Fi"],
            cast: ["Shameik Moore", "Hailee Steinfeld", "Oscar Isaac"],
            trailerKey: "shW9i6k8cB0",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "disney", name: "Disney+", availabilityType: .flatrate)
            ],
            magnetLinks: []
        ),

        // 9. Breaking Bad (TV Series)
        IndexedMediaDraft(
            id: 1396,
            mediaType: .tv,
            imdbID: "tt0903747",
            title: "Breaking Bad",
            originalTitle: "Breaking Bad",
            releaseYear: 2008,
            endYear: 2013,
            runtimeMinutes: 47,
            overview: "Nach einer unheilbaren Lungenkrebs-Diagnose beginnt der unscheinbare Chemielehrer Walter White gemeinsam mit seinem ehemaligen Schüler Jesse Pinkman hochreines Methamphetamin herzustellen, um die finanzielle Zukunft seiner Familie zu sichern.",
            posterURL: "https://image.tmdb.org/t/p/w500/ztkUQFLlC19CCMYHW9o1zWhJRNq.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/gc8PfyTqzqltKPW3X0cIVUGmagz.jpg",
            director: "Vince Gilligan",
            creators: ["Vince Gilligan"],
            imdbRating: 9.5,
            imdbIsEstimated: false,
            tmdbRatingPercent: 89,
            genres: ["Drama", "Krimi", "Thriller"],
            cast: ["Bryan Cranston", "Aaron Paul", "Anna Gunn", "Bob Odenkirk", "Giancarlo Esposito"],
            numberOfSeasons: 5,
            numberOfEpisodes: 62,
            seriesStatus: "Beendet",
            seasons: [
                SeasonInfo(number: 1, name: "Staffel 1", episodeCount: 7, airYear: 2008),
                SeasonInfo(number: 2, name: "Staffel 2", episodeCount: 13, airYear: 2009),
                SeasonInfo(number: 3, name: "Staffel 3", episodeCount: 13, airYear: 2010),
                SeasonInfo(number: 4, name: "Staffel 4", episodeCount: 13, airYear: 2011),
                SeasonInfo(number: 5, name: "Staffel 5", episodeCount: 16, airYear: 2012)
            ],
            trailerKey: "HhesaQXLuRY",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: [
                MagnetLinkItem(
                    id: "e5f60718293a4b5c6d7e8f901234567891021324",
                    title: "Breaking.Bad.S01-S05.Complete.1080p.BluRay.REMUX.AVC.DTS-HD.MA.5.1.MULTI.GERMAN",
                    magnetURI: "magnet:?xt=urn:btih:e5f60718293a4b5c6d7e8f901234567891021324&dn=Breaking.Bad.S01-S05.Complete.1080p.BluRay.REMUX.AVC.DTS-HD.MA.5.1.MULTI.GERMAN",
                    quality: "1080p",
                    sizeFormatted: "148.0 GB",
                    seeders: 129,
                    sourceName: "Torznab",
                    peers: 18,
                    sizeBytes: 158_913_789_952
                )
            ]
        ),

        // 10. Severance (TV Series)
        IndexedMediaDraft(
            id: 95396,
            mediaType: .tv,
            imdbID: "tt11280740",
            title: "Severance",
            originalTitle: "Severance",
            releaseYear: 2022,
            endYear: nil,
            runtimeMinutes: 50,
            overview: "Mark leitet ein Büro-Team bei Lumon Industries, dessen Erinnerungen durch einen chirurgischen Eingriff strikt zwischen Arbeits- und Privatleben getrennt wurden – bis ein mysteriöser Ex-Kollege ausserhalb der Arbeit auftaucht.",
            posterURL: "https://image.tmdb.org/t/p/w500/pPHpeI2X1qEd1CS1SeyrdhZ4qnT.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/ixgFmf1X59PUZam2qbAfskx2gQr.jpg",
            director: "Ben Stiller",
            creators: ["Dan Erickson"],
            imdbRating: 8.7,
            imdbIsEstimated: false,
            tmdbRatingPercent: 84,
            genres: ["Drama", "Mystery", "Sci-Fi"],
            cast: ["Adam Scott", "Britt Lower", "Zach Cherry", "John Turturro", "Patricia Arquette"],
            numberOfSeasons: 2,
            numberOfEpisodes: 19,
            seriesStatus: "Laufend",
            seasons: [
                SeasonInfo(number: 1, name: "Staffel 1", episodeCount: 9, airYear: 2022),
                SeasonInfo(number: 2, name: "Staffel 2", episodeCount: 10, airYear: 2025)
            ],
            trailerKey: "xEQP4VVuyrY",
            streamingProviders: [
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .flatrate)
            ],
            magnetLinks: [
                MagnetLinkItem(
                    id: "f60718293a4b5c6d7e8f90123456789102132435",
                    title: "Severance.S01.2160p.ATVP.WEB-DL.DDP5.1.Atmos.DV.HDR10.HEVC.MULTI.GERMAN",
                    magnetURI: "magnet:?xt=urn:btih:f60718293a4b5c6d7e8f90123456789102132435&dn=Severance.S01.2160p.ATVP.WEB-DL.DDP5.1.Atmos.DV.HDR10.HEVC.MULTI.GERMAN",
                    quality: "4K UHD",
                    sizeFormatted: "38.5 GB",
                    seeders: 204,
                    sourceName: "Torznab",
                    peers: 27,
                    sizeBytes: 41_339_057_152
                )
            ]
        ),

        // 11. Chernobyl (TV Mini-Series)
        IndexedMediaDraft(
            id: 87108,
            mediaType: .tv,
            imdbID: "tt7366338",
            title: "Chernobyl",
            originalTitle: "Chernobyl",
            releaseYear: 2019,
            endYear: 2019,
            runtimeMinutes: 65,
            overview: "Im April 1986 erschüttert eine verheerende Explosion das sowjetische Kernkraftwerk Tschernobyl. Die Miniserie rekonstruiert den Kampf der Wissenschaftler und Helfer gegen die Katastrophe und die staatliche Vertuschung.",
            posterURL: "https://image.tmdb.org/t/p/w500/hlLXt2tOPT6RRnjiUmoxyG1LTFi.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/900tHlUYUkp7Ol04XFSoAaEIXcT.jpg",
            director: "Johan Renck",
            creators: ["Craig Mazin"],
            imdbRating: 9.3,
            imdbIsEstimated: false,
            tmdbRatingPercent: 87,
            genres: ["Drama", "Historie"],
            cast: ["Jared Harris", "Stellan Skarsgård", "Emily Watson", "Paul Ritter"],
            numberOfSeasons: 1,
            numberOfEpisodes: 5,
            seriesStatus: "Beendet",
            seasons: [
                SeasonInfo(number: 1, name: "Miniserie", episodeCount: 5, airYear: 2019)
            ],
            trailerKey: "s9APLXM9Ei8",
            streamingProviders: [
                StreamingProvider(id: "sky-ch", name: "Sky/WOW", availabilityType: .flatrate),
                StreamingProvider(id: "hbomax", name: "HBO Max", availabilityType: .flatrate),
                StreamingProvider(id: "bluetv", name: "blue TV", availabilityType: .buy)
            ],
            magnetLinks: []
        ),

        // 12. Dark (TV Series)
        IndexedMediaDraft(
            id: 70523,
            mediaType: .tv,
            imdbID: "tt5753856",
            title: "Dark",
            originalTitle: "Dark",
            releaseYear: 2017,
            endYear: 2020,
            runtimeMinutes: 56,
            overview: "Das Verschwinden zweier Kinder in der deutschen Kleinstadt Winden legt die dunklen Geheimnisse und zerrütteten Beziehungen von vier Familien offen – verstrickt in ein Rätsel, das drei Generationen umspannt.",
            posterURL: "https://image.tmdb.org/t/p/w500/apbrbWs8M9lyOpJYU5WXrpFbk1Z.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/3lBDg3i6nn5R2NKFCJ6oKyUo2j5.jpg",
            director: "Baran bo Odar",
            creators: ["Baran bo Odar", "Jantje Friese"],
            imdbRating: 8.7,
            imdbIsEstimated: false,
            tmdbRatingPercent: 84,
            genres: ["Mystery", "Sci-Fi", "Drama"],
            cast: ["Louis Hofmann", "Lisa Vicari", "Maja Schöne", "Oliver Masucci"],
            numberOfSeasons: 3,
            numberOfEpisodes: 26,
            seriesStatus: "Beendet",
            seasons: [
                SeasonInfo(number: 1, name: "Staffel 1", episodeCount: 10, airYear: 2017),
                SeasonInfo(number: 2, name: "Staffel 2", episodeCount: 8, airYear: 2019),
                SeasonInfo(number: 3, name: "Staffel 3", episodeCount: 8, airYear: 2020)
            ],
            trailerKey: "rrwycJ08PSA",
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate)
            ],
            magnetLinks: []
        ),

        // 13. Shōgun (TV Series)
        IndexedMediaDraft(
            id: 126308,
            mediaType: .tv,
            imdbID: "tt2788316",
            title: "Shōgun",
            originalTitle: "Shōgun",
            releaseYear: 2024,
            endYear: nil,
            runtimeMinutes: 60,
            overview: "Im Japan des Jahres 1600 kämpft Fürst Yoshii Toranaga ums Überleben, als sich seine Feinde im Rat der Regenten gegen ihn verbünden – und ein gestrandeter englischer Navigator das Machtgefüge verändert.",
            posterURL: "https://image.tmdb.org/t/p/w500/7O4iVfOMQmdCSxhOg1WnzG1AgYT.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/5zmiBoMzeeVdQ62no55JOJMY498.jpg",
            director: "Jonathan van Tulleken",
            creators: ["Rachel Kondo", "Justin Marks"],
            imdbRating: 8.6,
            imdbIsEstimated: false,
            tmdbRatingPercent: 85,
            genres: ["Drama", "Historie", "Krieg"],
            cast: ["Hiroyuki Sanada", "Cosmo Jarvis", "Anna Sawai", "Tadanobu Asano"],
            numberOfSeasons: 1,
            numberOfEpisodes: 10,
            seriesStatus: "Laufend",
            seasons: [
                SeasonInfo(number: 1, name: "Staffel 1", episodeCount: 10, airYear: 2024)
            ],
            trailerKey: "yAN5uspO_hk",
            streamingProviders: [
                StreamingProvider(id: "disney", name: "Disney+", availabilityType: .flatrate)
            ],
            magnetLinks: []
        ),

        // 14. The Bear (TV Series)
        IndexedMediaDraft(
            id: 136315,
            mediaType: .tv,
            imdbID: "tt14452776",
            title: "The Bear: King of the Kitchen",
            originalTitle: "The Bear",
            releaseYear: 2022,
            endYear: nil,
            runtimeMinutes: 34,
            overview: "Der junge Spitzenkoch Carmy Berzatto kehrt aus der Welt der Haute Cuisine nach Chicago zurück, um den chaotischen Sandwich-Laden seines verstorbenen Bruders zu übernehmen.",
            posterURL: "https://image.tmdb.org/t/p/w500/sHFlbKS3WLqMnp9t2ghADIJFnuQ.jpg",
            backdropURL: "https://image.tmdb.org/t/p/w780/n1hqbSCtyBAxaXEl1Dj3ipXJAJG.jpg",
            director: "Christopher Storer",
            creators: ["Christopher Storer"],
            imdbRating: 8.5,
            imdbIsEstimated: false,
            tmdbRatingPercent: 83,
            genres: ["Drama", "Komödie"],
            cast: ["Jeremy Allen White", "Ayo Edebiri", "Ebon Moss-Bachrach", "Lionel Boyce"],
            numberOfSeasons: 3,
            numberOfEpisodes: 28,
            seriesStatus: "Laufend",
            seasons: [
                SeasonInfo(number: 1, name: "Staffel 1", episodeCount: 8, airYear: 2022),
                SeasonInfo(number: 2, name: "Staffel 2", episodeCount: 10, airYear: 2023),
                SeasonInfo(number: 3, name: "Staffel 3", episodeCount: 10, airYear: 2024)
            ],
            trailerKey: "y-cqqAJIXhs",
            streamingProviders: [
                StreamingProvider(id: "disney", name: "Disney+", availabilityType: .flatrate)
            ],
            magnetLinks: []
        )
    ]
}
