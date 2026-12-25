import Foundation

enum HomeMovieFilter: String, CaseIterable, Identifiable {
    case all = "Alle"
    case watchlist = "Watchlist"
    case watched = "Gesehen"
    case streaming = "Streaming"
    case favorites = "Favoriten"

    var id: String { rawValue }
}

enum WatchedSortFilter: String, CaseIterable, Identifiable {
    case chronological = "Chronologisch"
    case byRating = "Nach Bewertung"
    case thisYear = "Dieses Jahr"
    case monthly = "Monatlich"
    case rewatches = "Meistgesehen"

    var id: String { rawValue }
}
