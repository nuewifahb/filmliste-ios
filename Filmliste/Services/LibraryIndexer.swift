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
        let magnetConfig = settings.magnetConfiguration

        let tmdbID = movie.tmdbID
        let mediaType = movie.mediaType
        let service = self.tmdbService
        let provider = self.magnetProvider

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

        if includeMagnets && magnetConfig.isEnabled {
            let query = MagnetSearchQuery(
                mediaType: movie.mediaType,
                title: movie.title,
                originalTitle: movie.originalTitle,
                releaseYear: movie.releaseYear,
                imdbID: movie.imdbID,
                tmdbID: movie.tmdbID,
                seasonNumber: nil
            )
            if let fetched = try? await provider.searchMagnets(for: query, config: magnetConfig),
               !fetched.isEmpty {
                mergeMagnets(fetched, into: movie)
                try? context.save()
            }
        }
    }

    // MARK: - Targeted Magnet Refresh (Optional TV Season Filter)
    @discardableResult
    func refreshMagnets(
        for movie: Movie,
        seasonNumber: Int? = nil,
        in context: ModelContext
    ) async throws -> [MagnetLinkItem] {
        let settings = AppSettings.shared
        let magnetConfig = settings.magnetConfiguration
        guard magnetConfig.isEnabled else {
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
            seasonNumber: seasonNumber
        )

        let provider = self.magnetProvider
        let fetched = try await provider.searchMagnets(for: query, config: magnetConfig)
        if !fetched.isEmpty {
            mergeMagnets(fetched, into: movie, preserveExistingIndexerItems: seasonNumber != nil)
            try? context.save()
        }
        return movie.magnetLinks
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
        var merged: [MagnetLinkItem] = preserveExistingIndexerItems
            ? existing
            : existing.filter { $0.addedManually == true }

        var seenKeys = Set(merged.map { ($0.infoHash ?? $0.id).lowercased() })
        for item in incoming where item.isValidMagnet {
            let dedupeKey = (item.infoHash ?? item.id).lowercased()
            if seenKeys.insert(dedupeKey).inserted {
                merged.append(item)
            }
        }

        movie.magnetLinks = MagnetSortOption.bestQuality.sort(merged)
    }
}
