import Foundation
import Observation

/// Orchestrates debounced live TMDB search and concurrent metadata + CH streaming + Magnet-Link indexing
@MainActor
@Observable
final class AutoIndexCoordinator {
    var searchQuery: String = ""
    var searchHits: [TMDBSearchHit] = []
    var selectedDraft: IndexedMovieDraft?
    var isSearching: Bool = false
    var isIndexingDetail: Bool = false
    var isFetchingMagnets: Bool = false
    var statusMessage: String = "Auto-Index findet Cover, Beschreibung, Streamings & Rating..."
    var errorMessage: String?

    private let tmdbService = TMDBService()
    private let magnetProvider: any MagnetLinkProvider = ConfigurableMagnetService()
    private var searchTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?

    func onQueryChanged(_ newValue: String, settings: AppSettings) {
        searchQuery = newValue
        searchTask?.cancel()
        detailTask?.cancel()
        errorMessage = nil

        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchHits = []
            selectedDraft = nil
            isSearching = false
            isIndexingDetail = false
            statusMessage = "Auto-Index findet Cover, Beschreibung, Streamings & Rating..."
            return
        }

        isSearching = true
        statusMessage = "Suche & indiziere «\(trimmed)»..."

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }

            do {
                let hits = try await tmdbService.searchMovies(
                    query: trimmed,
                    apiKey: settings.tmdbAPIKey,
                    language: settings.languageCode
                )
                guard !Task.isCancelled else { return }
                self.searchHits = hits
                self.isSearching = false

                if let first = hits.first {
                    await selectSearchHit(first, settings: settings)
                } else {
                    self.selectedDraft = nil
                    self.statusMessage = "Keine Treffer für «\(trimmed)» gefunden."
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isSearching = false
                self.errorMessage = error.localizedDescription
                self.statusMessage = error.localizedDescription
            }
        }
    }

    func selectSearchHit(_ hit: TMDBSearchHit, settings: AppSettings) async {
        detailTask?.cancel()
        isIndexingDetail = true
        errorMessage = nil
        statusMessage = "Lade Cover, CH-Streamings, Ratings & Magnet-Links..."

        let tmdbKey = settings.tmdbAPIKey
        let omdbKey = settings.omdbAPIKey
        let region = settings.watchRegion
        let lang = settings.languageCode
        let magnetConfig = settings.magnetConfiguration

        let task = Task {
            do {
                let baseDraft = try await tmdbService.fetchCompleteMovie(
                    tmdbID: hit.id,
                    apiKey: tmdbKey,
                    omdbKey: omdbKey,
                    region: region,
                    language: lang
                )
                guard !Task.isCancelled else { return }

                // Immediately display rich movie card so UI feels instantaneous
                self.selectedDraft = baseDraft
                self.isIndexingDetail = false

                // Concurrently fetch Magnet-Links if configured
                if magnetConfig.isEnabled {
                    self.isFetchingMagnets = true
                    self.statusMessage = "Metadaten bereit • Suche passende Magnet-Links..."
                    let query = MagnetSearchQuery(
                        title: baseDraft.title,
                        originalTitle: baseDraft.originalTitle,
                        releaseYear: baseDraft.releaseYear,
                        imdbID: baseDraft.imdbID,
                        tmdbID: baseDraft.id
                    )
                    let magnets = (try? await magnetProvider.searchMagnets(for: query, config: magnetConfig)) ?? []
                    guard !Task.isCancelled else { return }
                    if var updated = self.selectedDraft, updated.id == baseDraft.id {
                        updated.magnetLinks = magnets
                        self.selectedDraft = updated
                    }
                    self.isFetchingMagnets = false
                    self.statusMessage = magnets.isEmpty
                        ? "Auto-Index abgeschlossen • Keine Magnet-Links vom Indexer"
                        : "Auto-Index abgeschlossen • \(magnets.count) Magnet-Link(s) bereit"
                } else {
                    self.statusMessage = settings.hasTMDBKey
                        ? "Auto-Index abgeschlossen (TMDB Live • Region \(region))"
                        : "Auto-Index bereit (Demo-Katalog • TMDB-Key in Einstellungen)"
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.isIndexingDetail = false
                self.isFetchingMagnets = false
                self.errorMessage = error.localizedDescription
                self.statusMessage = error.localizedDescription
            }
        }
        detailTask = task
        await task.value
    }

    /// Re-fetches metadata & magnet links for an already saved SwiftData Movie
    func refreshExistingMovie(_ movie: Movie, settings: AppSettings) async {
        let magnetConfig = settings.magnetConfiguration

        if let tmdbID = movie.tmdbID, settings.hasTMDBKey {
            if let fresh = try? await tmdbService.fetchCompleteMovie(
                tmdbID: tmdbID,
                apiKey: settings.tmdbAPIKey,
                omdbKey: settings.omdbAPIKey,
                region: settings.watchRegion,
                language: settings.languageCode
            ) {
                movie.overview = fresh.overview
                if !fresh.posterURL.isEmpty { movie.posterURL = fresh.posterURL }
                if !fresh.director.isEmpty { movie.director = fresh.director }
                movie.imdbID = fresh.imdbID ?? movie.imdbID
                movie.imdbRating = fresh.imdbRating ?? movie.imdbRating
                movie.tmdbRatingPercent = fresh.tmdbRatingPercent ?? movie.tmdbRatingPercent
                movie.communityFiveStarScore = fresh.communityFiveStarScore
                movie.genres = fresh.genres.isEmpty ? movie.genres : fresh.genres
                movie.cast = fresh.cast.isEmpty ? movie.cast : fresh.cast
                movie.streamingProviders = fresh.streamingProviders
            }
        }

        if magnetConfig.isEnabled {
            let query = MagnetSearchQuery(
                title: movie.title,
                originalTitle: movie.originalTitle,
                releaseYear: movie.releaseYear,
                imdbID: movie.imdbID,
                tmdbID: movie.tmdbID
            )
            if let magnets = try? await magnetProvider.searchMagnets(for: query, config: magnetConfig),
               !magnets.isEmpty {
                movie.magnetLinks = magnets
            }
        }
    }
}
