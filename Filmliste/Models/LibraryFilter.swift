import Foundation

enum LibraryViewMode: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }
    var label: String { self == .grid ? "Raster" : "Liste" }
    var symbol: String { self == .grid ? "square.grid.2x2" : "list.bullet" }
}

enum LibraryStatus: String, CaseIterable, Identifiable {
    case all = "Alle"
    case watchlist = "Watchlist"
    case watched = "Gesehen"
    case favorites = "Favoriten"

    var id: String { rawValue }

    func matches(_ item: Movie) -> Bool {
        switch self {
        case .all: return true
        case .watchlist: return item.isWatchlist && !item.isWatched
        case .watched: return item.isWatched
        case .favorites: return item.isFavorite
        }
    }
}

enum MediaTypeFilter: String, CaseIterable, Identifiable, Codable {
    case all = "Alle"
    case movies = "Filme"
    case series = "Serien"

    var id: String { rawValue }

    func matches(_ type: MediaType) -> Bool {
        switch self {
        case .all: return true
        case .movies: return type == .movie
        case .series: return type == .tv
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

    var label: String {
        switch self {
        case .recentlyAdded: return "Zuletzt hinzugefügt"
        case .imdb: return "IMDb-Bewertung"
        case .myRating: return "Meine Bewertung"
        case .yearNewest: return "Neueste zuerst"
        case .yearOldest: return "Älteste zuerst"
        case .title: return "Titel (A–Z)"
        case .runtime: return "Laufzeit"
        }
    }

    var symbol: String {
        switch self {
        case .recentlyAdded: return "clock"
        case .imdb: return "star.circle"
        case .myRating: return "person.crop.circle.badge.checkmark"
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
                Self.optionalDescending(lhs.imdbRating, rhs.imdbRating) ?? (lhs.addedAt > rhs.addedAt)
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
            guard genres.contains(where: { key.contains("|\($0)|") }) else { return false }
        }
        return true
    }
}
