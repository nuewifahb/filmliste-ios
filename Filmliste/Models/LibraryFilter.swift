import Foundation

enum LibraryViewMode: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }
    @MainActor var localizedTitle: String { self == .grid ? L10n.viewGrid : L10n.viewList }
    var symbol: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
}

enum LibraryStatus: String, CaseIterable, Identifiable {
    case all = "Alle"
    case watchlist = "Watchlist"
    case watched = "Gesehen"
    case favorites = "Favoriten"

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        switch self {
        case .all: return L10n.all
        case .watchlist: return L10n.watchlist
        case .watched: return L10n.watched
        case .favorites: return L10n.favorites
        }
    }

    func matches(_ item: Movie) -> Bool {
        switch self {
        case .all: return true
        case .watchlist: return item.isWatchlist && !item.isWatched
        case .watched: return item.isWatched
        case .favorites: return item.isFavorite
        }
    }

    static func fromStored(_ raw: String) -> LibraryStatus {
        if let exact = LibraryStatus(rawValue: raw) { return exact }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "all", "alle": return .all
        case "watchlist": return .watchlist
        case "watched", "gesehen": return .watched
        case "favorites", "favoriten": return .favorites
        default: return .all
        }
    }
}

enum MediaTypeFilter: String, CaseIterable, Identifiable, Codable {
    case all = "Alle"
    case movies = "Filme"
    case series = "Serien"

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        switch self {
        case .all: return L10n.all
        case .movies: return L10n.moviesWord
        case .series: return L10n.seriesPlural
        }
    }

    func matches(_ type: MediaType) -> Bool {
        switch self {
        case .all: return true
        case .movies: return type == .movie
        case .series: return type == .tv
        }
    }

    static func fromStored(_ raw: String) -> MediaTypeFilter {
        if let exact = MediaTypeFilter(rawValue: raw) { return exact }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "all", "alle": return .all
        case "movies", "movie", "filme", "film": return .movies
        case "series", "tv", "serien", "serie": return .series
        default: return .all
        }
    }
}

enum WatchedSort: String, CaseIterable, Identifiable {
    case date
    case myRating
    case imdb
    case title

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        let isEN = AppSettings.shared.appLanguage == .en
        switch self {
        case .date: return isEN ? "Date" : "Datum"
        case .myRating: return isEN ? "My Rating" : "Eigene Bewertung"
        case .imdb: return "IMDb"
        case .title: return isEN ? "Title" : "Titel"
        }
    }

    var symbol: String {
        switch self {
        case .date: return "calendar"
        case .myRating: return "star.fill"
        case .imdb: return "star.circle"
        case .title: return "textformat"
        }
    }
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case recentlyAdded
    case imdb
    case myRating
    case yearNewest
    case yearOldest
    case title
    case runtime

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        let isEN = AppSettings.shared.appLanguage == .en
        switch self {
        case .recentlyAdded: return isEN ? "Recently Added" : "Zuletzt hinzugefügt"
        case .imdb: return isEN ? "IMDb / TMDB Score" : "IMDb / TMDB"
        case .myRating: return isEN ? "My Rating" : "Meine Bewertung"
        case .yearNewest: return isEN ? "Newest First" : "Neueste zuerst"
        case .yearOldest: return isEN ? "Oldest First" : "Älteste zuerst"
        case .title: return isEN ? "Title (A–Z)" : "Titel (A–Z)"
        case .runtime: return isEN ? "Runtime" : "Laufzeit"
        }
    }

    var symbol: String {
        switch self {
        case .recentlyAdded: return "clock"
        case .imdb: return "star.circle"
        case .myRating: return "star.fill"
        case .yearNewest: return "calendar.badge.plus"
        case .yearOldest: return "calendar"
        case .title: return "textformat"
        case .runtime: return "timer"
        }
    }

    func sort(_ items: [Movie]) -> [Movie] {
        switch self {
        case .recentlyAdded:
            return items.sorted { $0.addedAt > $1.addedAt }
        case .imdb:
            return items.sorted { lhs, rhs in
                let l = lhs.verifiedIMDbRating ?? lhs.displayTMDBRating
                let r = rhs.verifiedIMDbRating ?? rhs.displayTMDBRating
                return Self.optionalDescending(l, r) ?? (lhs.addedAt > rhs.addedAt)
            }
        case .myRating:
            return items.sorted { lhs, rhs in
                Self.optionalDescending(lhs.userRating, rhs.userRating) ?? (lhs.addedAt > rhs.addedAt)
            }
        case .yearNewest:
            return items.sorted { lhs, rhs in
                lhs.releaseYear == rhs.releaseYear
                    ? lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                    : lhs.releaseYear > rhs.releaseYear
            }
        case .yearOldest:
            return items.sorted { lhs, rhs in
                lhs.releaseYear == rhs.releaseYear
                    ? lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                    : lhs.releaseYear < rhs.releaseYear
            }
        case .title:
            return items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .runtime:
            return items.sorted { lhs, rhs in
                let l = lhs.totalRuntimeMinutes
                let r = rhs.totalRuntimeMinutes
                if l == 0 && r != 0 { return false }
                if r == 0 && l != 0 { return true }
                return l < r
            }
        }
    }

    /// Returns nil when equal; nil values always sort last.
    private static func optionalDescending(_ lhs: Double?, _ rhs: Double?) -> Bool? {
        switch (lhs, rhs) {
        case let (l?, r?):
            return l == r ? nil : l > r
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        case (.none, .none):
            return nil
        }
    }
}

struct LibraryFilterState: Equatable {
    var mediaType: MediaTypeFilter = .all
    var providers: Set<String> = []
    var genres: Set<String> = []

    var activeCount: Int {
        (mediaType == .all ? 0 : 1) + providers.count + genres.count
    }

    var isActive: Bool { activeCount > 0 }

    mutating func reset() {
        mediaType = .all
        providers.removeAll()
        genres.removeAll()
    }

    func matches(_ item: Movie) -> Bool {
        guard mediaType.matches(item.mediaType) else { return false }
        if !providers.isEmpty {
            let key = item.providerKey
            guard providers.contains(where: { key.contains("|\($0)|") }) else { return false }
        }
        if !genres.isEmpty {
            let key = item.genreKey
            let matched = genres.contains { selected in
                if key.contains("|\(selected)|") {
                    return true
                }
                // Match composite TV genres cleanly
                if (selected == "Sci-Fi" || selected == "Fantasy")
                    && key.contains("|\(GenreCatalog.sciFiFantasyComposite)|") {
                    return true
                }
                if (selected == "Action" || selected == "Abenteuer")
                    && key.contains("|\(GenreCatalog.actionAdventureComposite)|") {
                    return true
                }
                return false
            }
            guard matched else { return false }
        }
        return true
    }
}
