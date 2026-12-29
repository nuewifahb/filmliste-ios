import Foundation

enum StatsScope: String, CaseIterable, Identifiable {
    case all
    case watched

    var id: String { rawValue }

    @MainActor
    var localizedTitle: String {
        self == .all ? L10n.all : L10n.watched
    }
}

struct RatingHistogramBucket: Identifiable, Hashable {
    let id: String
    let label: String
    let count: Int
}

struct GenreStat: Identifiable, Hashable {
    let name: String
    let count: Int
    let ratio: Double
    var id: String { name }
}

struct ProviderCoverageStat: Identifiable, Hashable {
    let name: String
    let logoURL: String?
    let count: Int
    let percent: Int
    let ratio: Double
    var id: String { name }
}

struct LibraryStatsSnapshot {
    let totalCount: Int
    let movieCount: Int
    let seriesCount: Int
    let watchedCount: Int
    let watchedMovieCount: Int
    let watchedSeriesCount: Int
    let watchlistCount: Int
    let completionPercent: Int
    let totalWatchedMinutes: Int
    let ratedCount: Int
    let averageRating: Double?
    let ratingBuckets: [RatingHistogramBucket]
    let topGenresAll: [GenreStat]
    let topGenresWatched: [GenreStat]
    let providerCoverage: [ProviderCoverageStat]

    @MainActor
    var formattedWatchDuration: String {
        L10n.watchDuration(minutes: totalWatchedMinutes)
    }

    var formattedAverageRating: String {
        guard let averageRating else { return "–" }
        return "\(RatingFormatter.average(averageRating))/10"
    }

    var formattedAverageRatingSpaced: String {
        guard let averageRating else { return "–" }
        return "\(RatingFormatter.average(averageRating)) / 10"
    }

    func topGenres(scope: StatsScope) -> [GenreStat] {
        scope == .watched ? topGenresWatched : topGenresAll
    }
}

/// Single source of truth for library, watched, rating, genre, and streaming statistics.
/// Shared by `WatchedView` and `ProfileView` so displayed numbers always match identically.
@MainActor
enum LibraryStatsService {
    static func compute(from allItems: [Movie]) -> LibraryStatsSnapshot {
        let totalCount = allItems.count
        let movieCount = allItems.filter { !$0.isSeries }.count
        let seriesCount = allItems.filter { $0.isSeries }.count

        let watchedItems = allItems.filter { $0.isWatched }
        let watchedCount = watchedItems.count
        let watchedMovieCount = watchedItems.filter { !$0.isSeries }.count
        let watchedSeriesCount = watchedItems.filter { $0.isSeries }.count
        let watchlistCount = allItems.filter { $0.isWatchlist && !$0.isWatched }.count

        let completionPercent = totalCount > 0
            ? Int((Double(watchedCount) / Double(totalCount) * 100.0).rounded())
            : 0

        let totalWatchedMinutes = allItems.reduce(0) { partial, item in
            partial + watchedMinutes(for: item)
        }

        let ratedValues = allItems.compactMap { $0.userRating }.filter { $0 > 0 }
        let ratedCount = ratedValues.count
        let averageRating = ratedValues.isEmpty
            ? nil
            : ratedValues.reduce(0.0, +) / Double(ratedValues.count)

        // Unambiguous buckets covering every 0.5 step from 0.5 through 10.0
        let ratingBuckets: [RatingHistogramBucket] = [
            RatingHistogramBucket(id: "b1", label: "≤2", count: ratedValues.filter { $0 <= 2.0 }.count),
            RatingHistogramBucket(id: "b2", label: "2.5–4", count: ratedValues.filter { $0 >= 2.5 && $0 <= 4.0 }.count),
            RatingHistogramBucket(id: "b3", label: "4.5–6", count: ratedValues.filter { $0 >= 4.5 && $0 <= 6.0 }.count),
            RatingHistogramBucket(id: "b4", label: "6.5–8", count: ratedValues.filter { $0 >= 6.5 && $0 <= 8.0 }.count),
            RatingHistogramBucket(id: "b5", label: "8.5–10", count: ratedValues.filter { $0 >= 8.5 }.count)
        ]

        let topGenresAll = computeTopGenres(from: allItems)
        let topGenresWatched = computeTopGenres(from: watchedItems)
        let providerCoverage = computeProviderCoverage(from: allItems)

        return LibraryStatsSnapshot(
            totalCount: totalCount,
            movieCount: movieCount,
            seriesCount: seriesCount,
            watchedCount: watchedCount,
            watchedMovieCount: watchedMovieCount,
            watchedSeriesCount: watchedSeriesCount,
            watchlistCount: watchlistCount,
            completionPercent: completionPercent,
            totalWatchedMinutes: totalWatchedMinutes,
            ratedCount: ratedCount,
            averageRating: averageRating,
            ratingBuckets: ratingBuckets,
            topGenresAll: topGenresAll,
            topGenresWatched: topGenresWatched,
            providerCoverage: providerCoverage
        )
    }

    static func watchedMinutes(for item: Movie) -> Int {
        if !item.isSeries {
            return item.isWatched ? max(0, item.runtimeMinutes) : 0
        }
        let perEpisode = item.runtimeMinutes > 0 ? item.runtimeMinutes : 45
        let regularSeasons = item.seasons.filter { $0.number > 0 }
        let seasonEpisodeSum = regularSeasons.reduce(0) { $0 + $1.episodeCount }
        if item.isWatched {
            let totalEpisodes = max(item.numberOfEpisodes, seasonEpisodeSum, 1)
            return perEpisode * totalEpisodes
        }
        let watchedSet = item.watchedSeasons
        guard !watchedSet.isEmpty else { return 0 }
        let completedEpisodes = regularSeasons
            .filter { watchedSet.contains($0.number) }
            .reduce(0) { $0 + $1.episodeCount }
        return perEpisode * completedEpisodes
    }

    private static func computeTopGenres(from subset: [Movie]) -> [GenreStat] {
        guard !subset.isEmpty else { return [] }
        var counts: [String: Int] = [:]
        for item in subset {
            let uniqueGenres = Set(item.genres.filter { !$0.isEmpty })
            for genre in uniqueGenres {
                counts[genre, default: 0] += 1
            }
        }
        let sorted = counts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
        }
        let denom = Double(max(1, subset.count))
        return Array(sorted.prefix(6)).map { pair in
            GenreStat(
                name: pair.key,
                count: pair.value,
                ratio: min(1.0, Double(pair.value) / denom)
            )
        }
    }

    private static func computeProviderCoverage(from allItems: [Movie]) -> [ProviderCoverageStat] {
        let coreProviders = AppTheme.coreSwissProviders

        // Cache any real logo URLs already saved inside library items
        var logoLookup: [String: String] = [:]
        for item in allItems {
            for provider in item.streamingProviders {
                if let logo = provider.logoURL, !logo.isEmpty, logoLookup[provider.name] == nil {
                    logoLookup[provider.name] = logo
                }
            }
        }

        let denom = max(1, allItems.count)
        let stats = coreProviders.map { providerName -> ProviderCoverageStat in
            let token = "|\(providerName)|"
            let matching = allItems.filter { $0.providerKey.contains(token) }.count
            let ratio = allItems.isEmpty ? 0.0 : Double(matching) / Double(denom)
            let pct = allItems.isEmpty ? 0 : Int((ratio * 100.0).rounded())
            let logoURL = logoLookup[providerName] ?? AppTheme.defaultProviderLogoURL(for: providerName)
            return ProviderCoverageStat(
                name: providerName,
                logoURL: logoURL,
                count: matching,
                percent: pct,
                ratio: min(1.0, ratio)
            )
        }

        return stats.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            let li = coreProviders.firstIndex(of: lhs.name) ?? 0
            let ri = coreProviders.firstIndex(of: rhs.name) ?? 0
            return li < ri
        }
    }
}
