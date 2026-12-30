import Foundation
import Observation
import SwiftData

/// Central background indexer for instant optimistic library insertion, full TMDB/OMDb hydration, and Magnet-Link discovery.
@MainActor
@Observable
final class LibraryIndexer {
    static let shared = LibraryIndexer()

    var activeKeys: Set<String> = []

    private let tmdbService = TMDBService()
    private let magnetProvider: any MagnetLinkProvider = ConfigurableMagnetService()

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
        let key = trackingKey(for: movie)
        activeKeys.insert(key)
        movie.isIndexing = true
        try? context.save()

        defer {
            activeKeys.remove(key)
            movie.isIndexing = false
            movie.lastIndexedAt = .now
            try? context.save()
        }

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

        if let tmdbID, tmdbID > 0 {
            if let draft = try? await service.fetchCompleteMedia(
                tmdbID: tmdbID,
                mediaType: mediaType,
                apiKey: tmdbKey,
                omdbKey: omdbKey,
                region: region,
                language: language
            ) {
                draft.apply(to: movie)
                try? context.save()
            }
        }

        // Ensure IMDb ID exists before querying Stremio addons
        if (movie.imdbID == nil || movie.imdbID?.isEmpty == true),
           let tmdbID = movie.tmdbID, tmdbID > 0 {
            if let resolvedIMDb = await service.fetchExternalIMDbID(
                tmdbID: tmdbID,
                mediaType: movie.mediaType,
                apiKey: tmdbKey
            ) {
                movie.imdbID = resolvedIMDb
                try? context.save()
            }
        }

        if includeMagnets && dualConfig.hasAnyEnabled {
            let defaultSeason: Int? = movie.isSeries ? nextSeasonToWatch(for: movie) : nil
            let defaultEpisode: Int? = movie.isSeries ? 1 : nil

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
            if let fetched = try? await magnetService.searchDualSources(for: query, config: dualConfig),
               !fetched.isEmpty {
                let cacheKey = TorrentCacheService.cacheKey(
                    mediaType: movie.mediaType,
                    imdbID: movie.imdbID,
                    tmdbID: movie.tmdbID,
                    season: defaultSeason,
                    episode: defaultEpisode
                )
                TorrentCacheService.shared.store(fetched, for: cacheKey, config: dualConfig)
                mergeMagnets(fetched, into: movie, preserveExistingIndexerItems: movie.isSeries)
                try? context.save()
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
                movie.imdbID = resolvedIMDb
                try? context.save()
            }
        }

        let targetSeason: Int? = movie.isSeries ? max(1, seasonNumber ?? nextSeasonToWatch(for: movie)) : nil
        let targetEpisode: Int? = movie.isSeries ? max(1, episodeNumber ?? 1) : nil

        let cacheKey = TorrentCacheService.cacheKey(
            mediaType: movie.mediaType,
            imdbID: movie.imdbID,
            tmdbID: movie.tmdbID,
            season: targetSeason,
            episode: targetEpisode
        )

        if !forceRefresh, let cached = TorrentCacheService.shared.cachedItems(for: cacheKey, config: dualConfig) {
            if !cached.isEmpty {
                mergeMagnets(cached, into: movie, preserveExistingIndexerItems: movie.isSeries)
                try? context.save()
            }
            return movie.magnetLinks
        }

        let key = trackingKey(for: movie)
        activeKeys.insert(key)
        defer {
            activeKeys.remove(key)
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

        let fetched = try await ConfigurableMagnetService().searchDualSources(for: query, config: dualConfig)
        TorrentCacheService.shared.store(fetched, for: cacheKey, config: dualConfig)

        if !fetched.isEmpty {
            let preserveOthers = movie.isSeries && (targetSeason != nil || targetEpisode != nil)
            mergeMagnets(fetched, into: movie, preserveExistingIndexerItems: preserveOthers)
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
    private func scheduleBackgroundRefresh(for movie: Movie, in context: ModelContext) {
        let key = trackingKey(for: movie)
        activeKeys.insert(key)
        movie.isIndexing = true

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.refreshMetadata(for: movie, includeMagnets: true, in: context)
        }
    }

    private func trackingKey(for movie: Movie) -> String {
        movie.libraryKey ?? movie.id.uuidString
    }

    private func mergeMagnets(
        _ incoming: [MagnetLinkItem],
        into movie: Movie,
        preserveExistingIndexerItems: Bool = false
    ) {
        let existing = movie.magnetLinks
        let base: [MagnetLinkItem] = preserveExistingIndexerItems
            ? existing
            : existing.filter { $0.addedManually == true }

        let merged = ConfigurableMagnetService.mergeAndDeduplicate(incoming + base)
        movie.magnetLinks = merged
    }
}
