import Foundation
import SwiftData

/// Draft representation used during live search & auto-indexing before persisting to SwiftData
struct IndexedMovieDraft: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var imdbID: String?
    var title: String
    var originalTitle: String
    var releaseYear: Int
    var runtimeMinutes: Int
    var overview: String
    var posterURL: String
    var backdropURL: String
    var director: String
    var imdbRating: Double?
    var tmdbRatingPercent: Int?
    var communityFiveStarScore: Double
    var genres: [String]
    var cast: [String]
    var streamingProviders: [StreamingProvider]
    var magnetLinks: [MagnetLinkItem]

    var formattedRuntime: String {
        guard runtimeMinutes > 0 else { return "" }
        let h = runtimeMinutes / 60
        let m = runtimeMinutes % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    func toMovie(
        isWatchlist: Bool,
        isWatched: Bool,
        watchedDate: Date? = nil,
        userRating: Double? = nil,
        userComment: String = "",
        isFavorite: Bool = false
    ) -> Movie {
        Movie(
            tmdbID: id,
            imdbID: imdbID,
            title: title,
            originalTitle: originalTitle,
            releaseYear: releaseYear,
            runtimeMinutes: runtimeMinutes,
            overview: overview,
            posterURL: posterURL,
            backdropURL: backdropURL,
            director: director,
            imdbRating: imdbRating,
            tmdbRatingPercent: tmdbRatingPercent,
            communityFiveStarScore: communityFiveStarScore,
            genres: genres,
            cast: cast,
            streamingProviders: streamingProviders,
            magnetLinks: magnetLinks,
            isWatchlist: isWatchlist,
            isWatched: isWatched,
            watchedDate: isWatched ? (watchedDate ?? .now) : nil,
            userRating: userRating,
            userComment: userComment,
            isFavorite: isFavorite
        )
    }
}

enum SampleMovies {
    // MARK: - Initial Seed Data (matching screenshots on first launch)
    @MainActor
    static func seedIfNeeded(context: ModelContext, settings: AppSettings) {
        guard !settings.hasSeededInitialCatalog else { return }

        let cal = Calendar.current
        let now = Date.now
        let daysAgo: (Int) -> Date = { days in
            cal.date(byAdding: .day, value: -days, to: now) ?? now
        }

        let starter: [Movie] = [
            Movie(
                tmdbID: 693134,
                imdbID: "tt15239678",
                title: "Dune: Part Two",
                originalTitle: "Dune: Part Two",
                releaseYear: 2024,
                runtimeMinutes: 166,
                overview: "Paul Atreides schliesst sich Chani und den Fremen an, während er auf einem Rachefeldzug gegen die Verschwörer ist, die seine Familie zerstört haben.",
                posterURL: "https://image.tmdb.org/t/p/w500/1b8R8l88Qje9dn9OE8PY05Nxl1X.jpg",
                director: "Denis Villeneuve",
                imdbRating: 8.5,
                tmdbRatingPercent: 83,
                communityFiveStarScore: 4.8,
                genres: ["Sci-Fi", "Abenteuer"],
                cast: ["Timothée Chalamet", "Zendaya", "Rebecca Ferguson"],
                streamingProviders: [
                    StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                    StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent),
                    StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
                ],
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(11),
                userRating: 5.0,
                userComment: "Meisterwerk im IMAX!",
                isFavorite: true,
                addedAt: daysAgo(12)
            ),
            Movie(
                tmdbID: 872585,
                imdbID: "tt15398776",
                title: "Oppenheimer",
                originalTitle: "Oppenheimer",
                releaseYear: 2023,
                runtimeMinutes: 181,
                overview: "Die Geschichte des amerikanischen Wissenschaftlers J. Robert Oppenheimer und seiner Rolle bei der Entwicklung der Atombombe.",
                posterURL: "https://image.tmdb.org/t/p/w500/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg",
                director: "Christopher Nolan",
                imdbRating: 8.3,
                tmdbRatingPercent: 81,
                communityFiveStarScore: 4.7,
                genres: ["Drama", "Historie"],
                cast: ["Cillian Murphy", "Emily Blunt", "Robert Downey Jr."],
                streamingProviders: [
                    StreamingProvider(id: "wow", name: "Sky/WOW", availabilityType: .flatrate),
                    StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent)
                ],
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(23),
                userRating: 4.5,
                userComment: "",
                isFavorite: true,
                addedAt: daysAgo(25)
            ),
            Movie(
                tmdbID: 157336,
                imdbID: "tt0816692",
                title: "Interstellar",
                originalTitle: "Interstellar",
                releaseYear: 2014,
                runtimeMinutes: 169,
                overview: "Ein Team von Entdeckern reist durch ein Wurmloch im Weltraum, um das Überleben der Menschheit zu sichern.",
                posterURL: "https://image.tmdb.org/t/p/w500/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg",
                director: "Christopher Nolan",
                imdbRating: 8.7,
                tmdbRatingPercent: 84,
                communityFiveStarScore: 4.9,
                genres: ["Sci-Fi", "Drama"],
                cast: ["Matthew McConaughey", "Anne Hathaway", "Jessica Chastain"],
                streamingProviders: [
                    StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                    StreamingProvider(id: "paramount", name: "Paramount+", availabilityType: .flatrate)
                ],
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(30),
                isRewatch: true,
                userRating: 5.0,
                userComment: "Lieblingsfilm",
                isFavorite: true,
                addedAt: daysAgo(45)
            ),
            Movie(
                tmdbID: 569094,
                imdbID: "tt9362722",
                title: "Spider-Man: Across the Spider-Verse",
                originalTitle: "Spider-Man: Across the Spider-Verse",
                releaseYear: 2023,
                runtimeMinutes: 140,
                overview: "Miles Morales katapultiert sich durch das Multiversum und trifft auf ein Team von Spider-Menschen, die dessen Existenz schützen sollen.",
                posterURL: "https://image.tmdb.org/t/p/w500/8Vt6mWEReuy4Of61Lnj5Xj704m8.jpg",
                director: "Joaquim Dos Santos",
                imdbRating: 8.6,
                tmdbRatingPercent: 84,
                communityFiveStarScore: 4.8,
                genres: ["Animation", "Action", "Sci-Fi"],
                cast: ["Shameik Moore", "Hailee Steinfeld", "Oscar Isaac"],
                streamingProviders: [
                    StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                    StreamingProvider(id: "disney", name: "Disney+", availabilityType: .flatrate)
                ],
                isWatchlist: true,
                isWatched: false,
                isFavorite: false,
                addedAt: daysAgo(18)
            ),
            Movie(
                tmdbID: 545611,
                imdbID: "tt6710474",
                title: "Everything Everywhere All at Once",
                originalTitle: "Everything Everywhere All at Once",
                releaseYear: 2022,
                runtimeMinutes: 139,
                overview: "Eine erschöpfte chinesische Einwanderin wird in ein verrücktes Abenteuer hineingezogen, in dem nur sie die Welt retten kann, indem sie andere Universen erkundet.",
                posterURL: "https://image.tmdb.org/t/p/w500/w3LxiVYdWWRvEVdn5RYq6jIqkb1.jpg",
                director: "Daniel Kwan, Daniel Scheinert",
                imdbRating: 7.8,
                tmdbRatingPercent: 78,
                communityFiveStarScore: 4.6,
                genres: ["Sci-Fi", "Action", "Komödie"],
                cast: ["Michelle Yeoh", "Ke Huy Quan", "Stephanie Hsu"],
                streamingProviders: [
                    StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                    StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate)
                ],
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(43),
                userRating: 4.0,
                isFavorite: false,
                addedAt: daysAgo(50)
            ),
            Movie(
                tmdbID: 335984,
                imdbID: "tt1856101",
                title: "Blade Runner 2049",
                originalTitle: "Blade Runner 2049",
                releaseYear: 2017,
                runtimeMinutes: 164,
                overview: "Ein junger Blade Runner entdeckt ein lange gehütetes Geheimnis, das ihn auf die Spur des seit dreissig Jahren verschwundenen Rick Deckard führt.",
                posterURL: "https://image.tmdb.org/t/p/w500/gajva2L0rPYkEWjzgFlBXCAVBE5.jpg",
                director: "Denis Villeneuve",
                imdbRating: 8.0,
                tmdbRatingPercent: 76,
                communityFiveStarScore: 4.5,
                genres: ["Sci-Fi", "Drama"],
                cast: ["Ryan Gosling", "Harrison Ford", "Ana de Armas"],
                streamingProviders: [
                    StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                    StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .rent)
                ],
                isWatchlist: false,
                isWatched: true,
                watchedDate: daysAgo(51),
                userRating: 4.5,
                isFavorite: true,
                addedAt: daysAgo(60)
            )
        ]

        for movie in starter {
            context.insert(movie)
        }
        try? context.save()
        settings.hasSeededInitialCatalog = true
    }

    // MARK: - Offline / Demo Auto-Index Catalog (works immediately before adding TMDB key)
    static let fallbackCatalog: [IndexedMovieDraft] = [
        IndexedMovieDraft(
            id: 558449,
            imdbID: "tt9218128",
            title: "Gladiator II",
            originalTitle: "Gladiator II",
            releaseYear: 2024,
            runtimeMinutes: 148,
            overview: "Jahrzehnte nach dem Tod des Helden Maximus tritt Lucius das Erbe im Kolosseum an, nachdem seine Heimat von den tyrannischen Kaisern Roms erobert wurde.",
            posterURL: "https://image.tmdb.org/t/p/w500/2cxhvwyEwRlysAmRH4iodkvo0z5.jpg",
            backdropURL: "",
            director: "Ridley Scott",
            imdbRating: 7.8,
            tmdbRatingPercent: 82,
            communityFiveStarScore: 4.5,
            genres: ["Action", "Drama", "Historie"],
            cast: ["Paul Mescal", "Pedro Pascal", "Denzel Washington"],
            streamingProviders: [
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy),
                StreamingProvider(id: "wow", name: "Sky/WOW", availabilityType: .flatrate)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 693134,
            imdbID: "tt15239678",
            title: "Dune: Part Two",
            originalTitle: "Dune: Part Two",
            releaseYear: 2024,
            runtimeMinutes: 166,
            overview: "Paul Atreides schliesst sich Chani und den Fremen an, um Rache an den Verschwörern zu nehmen, die seine Familie vernichtet haben.",
            posterURL: "https://image.tmdb.org/t/p/w500/1b8R8l88Qje9dn9OE8PY05Nxl1X.jpg",
            backdropURL: "",
            director: "Denis Villeneuve",
            imdbRating: 8.5,
            tmdbRatingPercent: 83,
            communityFiveStarScore: 4.8,
            genres: ["Sci-Fi", "Abenteuer"],
            cast: ["Timothée Chalamet", "Zendaya", "Rebecca Ferguson"],
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 872585,
            imdbID: "tt15398776",
            title: "Oppenheimer",
            originalTitle: "Oppenheimer",
            releaseYear: 2023,
            runtimeMinutes: 181,
            overview: "Die Geschichte des Physikers J. Robert Oppenheimer und seiner leitenden Rolle beim Manhattan-Projekt.",
            posterURL: "https://image.tmdb.org/t/p/w500/8Gxv8gSFCU0XGDykEGv7zR1n2ua.jpg",
            backdropURL: "",
            director: "Christopher Nolan",
            imdbRating: 8.3,
            tmdbRatingPercent: 81,
            communityFiveStarScore: 4.7,
            genres: ["Drama", "Historie"],
            cast: ["Cillian Murphy", "Emily Blunt", "Robert Downey Jr."],
            streamingProviders: [
                StreamingProvider(id: "wow", name: "Sky/WOW", availabilityType: .flatrate),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 414906,
            imdbID: "tt1877830",
            title: "The Batman",
            originalTitle: "The Batman",
            releaseYear: 2022,
            runtimeMinutes: 176,
            overview: "In seinem zweiten Jahr der Verbrechensbekämpfung deckt Batman Korruption in Gotham City auf, während er den Serienmörder Riddler jagt.",
            posterURL: "https://image.tmdb.org/t/p/w500/74xTEgt7R36Fpooo50r9T25onhq.jpg",
            backdropURL: "",
            director: "Matt Reeves",
            imdbRating: 7.8,
            tmdbRatingPercent: 77,
            communityFiveStarScore: 4.4,
            genres: ["Krimi", "Mystery", "Thriller"],
            cast: ["Robert Pattinson", "Zoë Kravitz", "Paul Dano"],
            streamingProviders: [
                StreamingProvider(id: "netflix", name: "Netflix", availabilityType: .flatrate),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 27205,
            imdbID: "tt1375666",
            title: "Inception",
            originalTitle: "Inception",
            releaseYear: 2010,
            runtimeMinutes: 148,
            overview: "Dom Cobb ist ein begnadeter Dieb, der Geheimnisse aus den Tiefen des Unterbewusstseins während der Traumphase stiehlt.",
            posterURL: "https://image.tmdb.org/t/p/w500/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg",
            backdropURL: "",
            director: "Christopher Nolan",
            imdbRating: 8.8,
            tmdbRatingPercent: 84,
            communityFiveStarScore: 4.8,
            genres: ["Action", "Sci-Fi", "Abenteuer"],
            cast: ["Leonardo DiCaprio", "Joseph Gordon-Levitt", "Elliot Page"],
            streamingProviders: [
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 933260,
            imdbID: "tt17526714",
            title: "The Substance",
            originalTitle: "The Substance",
            releaseYear: 2024,
            runtimeMinutes: 141,
            overview: "Eine verblassende Berühmtheit beschliesst, ein Schwarzmarkt-Medikament zu verwenden, das vorübergehend eine jüngere, bessere Version von ihr selbst erzeugt.",
            posterURL: "https://image.tmdb.org/t/p/w500/lqoMzCcZYEFK729d6qzt349fB4o.jpg",
            backdropURL: "",
            director: "Coralie Fargeat",
            imdbRating: 7.4,
            tmdbRatingPercent: 73,
            communityFiveStarScore: 4.2,
            genres: ["Horror", "Sci-Fi", "Drama"],
            cast: ["Demi Moore", "Margaret Qualley", "Dennis Quaid"],
            streamingProviders: [
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .rent),
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .rent)
            ],
            magnetLinks: []
        ),
        IndexedMovieDraft(
            id: 496243,
            imdbID: "tt6751668",
            title: "Parasite",
            originalTitle: "Gisaengchung",
            releaseYear: 2019,
            runtimeMinutes: 133,
            overview: "Die arbeitslose Familie Kim schleicht sich nach und nach in den Haushalt der wohlhabenden Familie Park ein – mit unvorhersehbaren Folgen.",
            posterURL: "https://image.tmdb.org/t/p/w500/7IiTTgloJzvGI1TAYymCfbfl3vT.jpg",
            backdropURL: "",
            director: "Bong Joon-ho",
            imdbRating: 8.5,
            tmdbRatingPercent: 85,
            communityFiveStarScore: 4.8,
            genres: ["Komödie", "Thriller", "Drama"],
            cast: ["Song Kang-ho", "Lee Sun-kyun", "Cho Yeo-jeong"],
            streamingProviders: [
                StreamingProvider(id: "prime", name: "Prime Video", availabilityType: .flatrate),
                StreamingProvider(id: "appletv", name: "Apple TV+", availabilityType: .buy)
            ],
            magnetLinks: []
        )
    ]
}
