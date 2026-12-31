import Foundation
import Observation
import SwiftData

/// Central background indexer for instant optimistic library insertion, full TMDB/OMDb hydration, and Magnet-Link discovery.
@MainActor
@Observable
final class LibraryIndexer {
    static let shared = LibraryIndexer()

    var activeKeys: Set<String> = []

    @ObservationIgnored private var activeKeyCounts: [String: Int] = [:]
    @ObservationIgnored private var inFlightMetadataTasks: [String: (includeMagnets: Bool, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var inFlightMagnetTasks: [String: Task<[MagnetLinkItem], Error>] = [:]

    private let tmdbService = TMDBService()

    private init() {}

    func isIndexing(key: String) -> Bool {
        activeKeys.contains(key)
    }

    // MARK: - Instant Optimistic Quick-Add + Background Full Indexing
    @discardableResult
    func quickAdd(
        hit: TMDBSearchHit,
        statusWatchlist: Bool = true,
        isWatched: Bool = false,
        in context: ModelContext
    ) -> Movie {
        let targetID: Int? = hit.tmdbID
        let targetTypeRaw = hit.mediaType.rawValue
        let descriptor = FetchDescriptor<Movie>(
            predicate: #Predicate<Movie> { item in
                item.tmdbID == targetID && item.mediaTypeRaw == targetTypeRaw
            }
        )

        if let existing = (try? context.fetch(descriptor))?.first {
            if isWatched {
                existing.isWatched = true
                if existing.watchedDate == nil {
                    existing.watchedDate = .now
                }
                existing.isWatchlist = false
            } else if statusWatchlist && !existing.isWatched {
                existing.isWatchlist = true
            }
            try? context.save()

            if existing.lastIndexedAt == nil && !existing.isIndexing {
                scheduleBackgroundRefresh(for: existing, in: context)
            }
            return existing
        }

        let minimalDraft = hit.toMinimalDraft()
        let movie = minimalDraft.toMovie(
            isWatchlist: isWatched ? false : statusWatchlist,
            isWatched: isWatched,
            watchedDate: isWatched ? .now : nil
        )
        movie.isIndexing = true
        context.insert(movie)
        try? context.save()

        scheduleBackgroundRefresh(for: movie, in: context)
        return movie
    }

    // MARK: - Full Metadata & Magnet Refresh
    func refreshMetadata(
        for movie: Movie,
        includeMagnets: Bool = true,
        in context: ModelContext
    ) async {
        guard isAlive(movie) else { return }
        let key = trackingKey(for: movie)

        if let existing = inFlightMetadataTasks[key] {
            await existing.task.value
            guard isAlive(movie) else { return }
            if existing.includeMagnets || !includeMagnets {
                return
            }
        }

        beginTracking(key: key, movie: movie, markMovieIndexing: true, in: context)
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performMetadataRefresh(
                for: movie,
                key: key,
                includeMagnets: includeMagnets,
                in: context
            )
        }
        inFlightMetadataTasks[key] = (includeMagnets: includeMagnets, task: task)
        await task.value
    }

    private func performMetadataRefresh(
        for movie: Movie,
        key: String,
        includeMagnets: Bool,
        in context: ModelContext
    ) async {
        defer {
            if inFlightMetadataTasks[key] != nil {
                inFlightMetadataTasks.removeValue(forKey: key)
            }
            endTracking(key: key, movie: movie, markMovieIndexed: true, in: context)
        }

        guard isAlive(movie) else { return }

        let settings = AppSettings.shared
        let tmdbKey = settings.cleanTMDBKey
        let omdbKey = settings.cleanOMDbKey
        let region = settings.watchRegion
        let language = settings.languageCode
        let dualConfig = settings.dualTorrentConfiguration

        let tmdbID = movie.tmdbID
        let mediaType = movie.mediaType
        let service = self.tmdbService
        let magnetService = ConfigurableMagnetService()

        var didFetchCompleteMedia = false
        if let tmdbID, tmdbID > 0 {
            if let draft = try? await service.fetchCompleteMedia(
                tmdbID: tmdbID,
                mediaType: mediaType,
                apiKey: tmdbKey,
                omdbKey: omdbKey,
                region: region,
                language: language
            ) {
                guard isAlive(movie) else { return }
                didFetchCompleteMedia = true
                draft.apply(to: movie)
                try? context.save()
            }
        }

        guard isAlive(movie) else { return }

        // Only query /external_ids when fetchCompleteMedia did NOT already run (it appends external_ids).
        if !didFetchCompleteMedia,
           (movie.imdbID == nil || movie.imdbID?.isEmpty == true),
           let tmdbID = movie.tmdbID, tmdbID > 0 {
            if let resolvedIMDb = await service.fetchExternalIMDbID(
                tmdbID: tmdbID,
                mediaType: movie.mediaType,
                apiKey: tmdbKey
            ) {
                guard isAlive(movie) else { return }
                movie.imdbID = resolvedIMDb
                try? context.save()
            }
        }

        guard isAlive(movie) else { return }

        if includeMagnets && dualConfig.hasAnyEnabled {
            let defaultSeason: Int? = movie.isSeries ? nextSeasonToWatch(for: movie) : nil
            let defaultEpisode: Int? = movie.isSeries ? 1 : nil
            let defaultEpisodeTag: String? = (movie.isSeries && defaultSeason != nil && defaultEpisode != nil)
                ? String(format: "S%02dE%02d", max(1, defaultSeason!), max(1, defaultEpisode!))
                : nil

            let query = MagnetSearchQuery(
                mediaType: movie.mediaType,
                title: movie.title,
                originalTitle: movie.originalTitle,
                releaseYear: movie.releaseYear,
                imdbID: movie.imdbID,
                tmdbID: movie.tmdbID,
                seasonNumber: defaultSeason,
                episodeNumber: defaultEpisode
            )

            if let fetched = try? await magnetService.searchDualSources(for: query, config: dualConfig) {
                guard isAlive(movie) else { return }
                let cacheKey = TorrentCacheService.cacheKey(
                    mediaType: movie.mediaType,
                    imdbID: movie.imdbID,
                    tmdbID: movie.tmdbID,
                    season: defaultSeason,
                    episode: defaultEpisode
                )
                TorrentCacheService.shared.store(fetched, for: cacheKey, config: dualConfig)
                if !fetched.isEmpty {
                    mergeMagnets(
                        fetched,
                        into: movie,
                        preserveOtherEpisodes: movie.isSeries,
                        replacingEpisodeTag: defaultEpisodeTag
                    )
                    try? context.save()
                }
            }
        }
    }

    // MARK: - Targeted Dual-Engine Torrent Refresh (Optional TV Season & Episode)
    @discardableResult
    func refreshMagnets(
        for movie: Movie,
        seasonNumber: Int? = nil,
        episodeNumber: Int? = nil,
        forceRefresh: Bool = false,
        in context: ModelContext
    ) async throws -> [MagnetLinkItem] {
        guard isAlive(movie) else { return [] }

        let settings = AppSettings.shared
        let dualConfig = settings.dualTorrentConfiguration
        guard dualConfig.hasAnyEnabled else {
            return movie.magnetLinks
        }

        // Ensure IMDb ID exists before querying Stremio addons
        if (movie.imdbID == nil || movie.imdbID?.isEmpty == true),
           let tmdbID = movie.tmdbID, tmdbID > 0 {
            if let resolvedIMDb = await tmdbService.fetchExternalIMDbID(
                tmdbID: tmdbID,
                mediaType: movie.mediaType,
                apiKey: settings.cleanTMDBKey
            ) {
                guard isAlive(movie) else { return [] }
                movie.imdbID = resolvedIMDb
                try? context.save()
            }
            guard isAlive(movie) else { return [] }
        }

        let targetSeason: Int? = movie.isSeries ? max(1, seasonNumber ?? nextSeasonToWatch(for: movie)) : nil
        let targetEpisode: Int? = movie.isSeries ? max(1, episodeNumber ?? 1) : nil
        let targetEpisodeTag: String? = (movie.isSeries && targetSeason != nil && targetEpisode != nil)
            ? String(format: "S%02dE%02d", targetSeason!, targetEpisode!)
            : nil

        let cacheKey = TorrentCacheService.cacheKey(
            mediaType: movie.mediaType,
            imdbID: movie.imdbID,
            tmdbID: movie.tmdbID,
            season: targetSeason,
            episode: targetEpisode
        )

        if !forceRefresh, let cached = TorrentCacheService.shared.cachedItems(for: cacheKey, config: dualConfig) {
            if !cached.isEmpty, isAlive(movie) {
                mergeMagnets(
                    cached,
                    into: movie,
                    preserveOtherEpisodes: movie.isSeries,
                    replacingEpisodeTag: targetEpisodeTag
                )
                try? context.save()
            }
            return isAlive(movie) ? movie.magnetLinks : []
        }

        if !forceRefresh, let existingTask = inFlightMagnetTasks[cacheKey] {
            let sharedFetched = try await existingTask.value
            guard isAlive(movie) else { return [] }
            if !sharedFetched.isEmpty {
                mergeMagnets(
                    sharedFetched,
                    into: movie,
                    preserveOtherEpisodes: movie.isSeries,
                    replacingEpisodeTag: targetEpisodeTag
                )
                try? context.save()
            }
            return movie.magnetLinks
        }

        let key = trackingKey(for: movie)
        beginTracking(key: key, movie: movie, markMovieIndexing: false, in: context)
        defer {
            endTracking(key: key, movie: movie, markMovieIndexed: false, in: context)
        }

        let query = MagnetSearchQuery(
            mediaType: movie.mediaType,
            title: movie.title,
            originalTitle: movie.originalTitle,
            releaseYear: movie.releaseYear,
            imdbID: movie.imdbID,
            tmdbID: movie.tmdbID,
            seasonNumber: targetSeason,
            episodeNumber: targetEpisode
        )

        let fetchTask = Task<[MagnetLinkItem], Error> {
            try await ConfigurableMagnetService().searchDualSources(for: query, config: dualConfig)
        }
        inFlightMagnetTasks[cacheKey] = fetchTask
        defer {
            inFlightMagnetTasks.removeValue(forKey: cacheKey)
        }

        let fetched = try await fetchTask.value
        TorrentCacheService.shared.store(fetched, for: cacheKey, config: dualConfig)

        guard isAlive(movie) else { return [] }

        let preserveOthers = movie.isSeries && (targetSeason != nil || targetEpisode != nil)
        if !fetched.isEmpty || forceRefresh {
            mergeMagnets(
                fetched,
                into: movie,
                preserveOtherEpisodes: preserveOthers,
                replacingEpisodeTag: forceRefresh ? targetEpisodeTag : targetEpisodeTag
            )
            try? context.save()
        }
        return movie.magnetLinks
    }

    func nextSeasonToWatch(for movie: Movie) -> Int {
        let regular = movie.seasons.filter { $0.number > 0 }.sorted { $0.number < $1.number }
        let watched = movie.watchedSeasons
        if let next = regular.first(where: { !watched.contains($0.number) }) {
            return next.number
        }
        return regular.first?.number ?? 1
    }

    // MARK: - Private Helpers
    private func isAlive(_ movie: Movie) -> Bool {
        movie.modelContext != nil && !movie.isDeleted
    }

    private func beginTracking(
        key: String,
        movie: Movie,
        markMovieIndexing: Bool,
        in context: ModelContext
    ) {
        let nextCount = (activeKeyCounts[key] ?? 0) + 1
        activeKeyCounts[key] = nextCount
        activeKeys.insert(key)
        if markMovieIndexing, isAlive(movie), !movie.isIndexing {
            movie.isIndexing = true
            try? context.save()
        }
    }

    private func endTracking(
        key: String,
        movie: Movie,
        markMovieIndexed: Bool,
        in context: ModelContext
    ) {
        let remaining = max(0, (activeKeyCounts[key] ?? 1) - 1)
        if remaining == 0 {
            activeKeyCounts.removeValue(forKey: key)
            activeKeys.remove(key)
            if isAlive(movie) {
                if movie.isIndexing {
                    movie.isIndexing = false
                }
                if markMovieIndexed {
                    movie.lastIndexedAt = .now
                }
                try? context.save()
            }
        } else {
            activeKeyCounts[key] = remaining
            if markMovieIndexed, isAlive(movie) {
                movie.lastIndexedAt = .now
                try? context.save()
            }
        }
    }

    private func scheduleBackgroundRefresh(for movie: Movie, in context: ModelContext) {
        Task { @MainActor [weak self] in
            guard let self, self.isAlive(movie) else { return }
            await self.refreshMetadata(for: movie, includeMagnets: true, in: context)
        }
    }

    private func trackingKey(for movie: Movie) -> String {
        movie.libraryKey ?? movie.id.uuidString
    }

    private func mergeMagnets(
        _ incoming: [MagnetLinkItem],
        into movie: Movie,
        preserveOtherEpisodes: Bool,
        replacingEpisodeTag: String? = nil
    ) {
        let existing = movie.magnetLinks
        let base: [MagnetLinkItem]
        if preserveOtherEpisodes {
            if let tag = replacingEpisodeTag {
                base = existing.filter { item in
                    item.addedManually == true || item.episodeTag != tag
                }
            } else {
                base = existing
            }
        } else {
            base = existing.filter { $0.addedManually == true }
        }

        let merged = ConfigurableMagnetService.mergeAndDeduplicate(incoming + base)
        movie.magnetLinks = merged
    }
}
