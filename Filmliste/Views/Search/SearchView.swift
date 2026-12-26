import SwiftData
import SwiftUI

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var libraryItems: [Movie]

    @Bindable private var settings = AppSettings.shared
    @AppStorage(AppSettings.StorageKeys.recentSearches) private var recentSearchesJSON: String = "[]"

    @State private var query: String = ""
    @State private var filter: MediaTypeFilter = .all
    @State private var searchResults: [TMDBSearchHit] = []
    @State private var trendingResults: [TMDBSearchHit] = []
    @State private var isSearching: Bool = false
    @State private var isLoadingTrending: Bool = false
    @State private var searchErrorMessage: String?
    @State private var selectedHit: TMDBSearchHit?
    @State private var showingSettings: Bool = false

    private let tmdbService = TMDBService()
    private let gridColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 11, alignment: .top),
        GridItem(.flexible(), spacing: 11, alignment: .top),
        GridItem(.flexible(), spacing: 11, alignment: .top)
    ]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isShowingSearchResults: Bool {
        !trimmedQuery.isEmpty
    }

    private var recentSearches: [String] {
        guard let data = recentSearchesJSON.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return decoded
    }

    private var savedMoviesByKey: [String: Movie] {
        var map: [String: Movie] = [:]
        for item in libraryItems {
            if let key = item.libraryKey {
                map[key] = item
            }
        }
        return map
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    filterPickerSection

                    if !settings.hasTMDBKey {
                        offlineBanner
                    }

                    if isShowingSearchResults {
                        liveSearchResultsSection
                    } else {
                        discoveryEmptySearchSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Suche")
            .navigationBarTitleDisplayMode(.large)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Filme & Serien suchen"
            )
            .onSubmit(of: .search) {
                recordRecentSearch(trimmedQuery)
            }
            .task(id: "\(trimmedQuery)|\(filter.rawValue)|\(settings.cleanTMDBKey)|\(settings.languageCode)") {
                await performDebouncedSearch()
            }
            .task(id: "trending|\(filter.rawValue)|\(settings.cleanTMDBKey)|\(settings.languageCode)") {
                await loadTrending()
            }
            .sheet(item: $selectedHit) { hit in
                NavigationStack {
                    if let existing = savedMoviesByKey[hit.id] {
                        MediaDetailView(movie: existing)
                    } else {
                        MediaDetailView(draft: hit.toMinimalDraft())
                    }
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }

    // MARK: - Media Type Filter
    private var filterPickerSection: some View {
        Picker("Medientyp", selection: $filter) {
            ForEach(MediaTypeFilter.allCases) { option in
                Text(option.rawValue)
                    .tag(option)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: filter) { _, _ in
            Haptics.selection()
        }
    }

    // MARK: - Subtle Non-Intrusive API Key Banner
    private var offlineBanner: some View {
        Button {
            Haptics.light()
            showingSettings = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.imdbGold)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Offline-Katalog aktiv")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Text("TMDB API-Key hinterlegen für die komplette Live-Suche")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Live Search Results
    @ViewBuilder
    private var liveSearchResultsSection: some View {
        let lookup = savedMoviesByKey

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Suchergebnisse")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)

                if isSearching {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.leading, 4)
                } else if !searchResults.isEmpty {
                    Text("\(searchResults.count)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                }

                Spacer()
            }

            if let searchErrorMessage, searchResults.isEmpty && !isSearching {
                emptyStateCard(
                    icon: "exclamationmark.triangle",
                    title: "Suche fehlgeschlagen",
                    subtitle: searchErrorMessage
                )
            } else if searchResults.isEmpty && !isSearching {
                emptyStateCard(
                    icon: "magnifyingglass",
                    title: "Keine Treffer gefunden",
                    subtitle: "Prüfe die Schreibweise oder wechsle den Filter zwischen Filme und Serien."
                )
            } else {
                posterGrid(hits: searchResults, lookup: lookup)
            }
        }
    }

    // MARK: - Empty Search State (Recent Searches + Trending)
    private var discoveryEmptySearchSection: some View {
        let lookup = savedMoviesByKey

        return VStack(alignment: .leading, spacing: 22) {
            if !recentSearches.isEmpty {
                recentSearchesBar
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Trends der Woche")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(AppTheme.textPrimary)

                    if isLoadingTrending {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.leading, 4)
                    }

                    Spacer()
                }

                if trendingResults.isEmpty && !isLoadingTrending {
                    emptyStateCard(
                        icon: "sparkles.tv",
                        title: "Keine Trends verfügbar",
                        subtitle: "Suche oben direkt nach einem Film oder einer Serie."
                    )
                } else {
                    posterGrid(hits: trendingResults, lookup: lookup)
                }
            }
        }
    }

    private var recentSearchesBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Letzte Suchen")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)

                Spacer()

                Button {
                    Haptics.light()
                    clearRecentSearches()
                } label: {
                    Text("Löschen")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(recentSearches, id: \.self) { term in
                        Button {
                            Haptics.selection()
                            query = term
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(AppTheme.textTertiary)
                                Text(term)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                AppTheme.surfaceElevated,
                                in: Capsule(style: .continuous)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 3-Column Poster Grid
    private func posterGrid(hits: [TMDBSearchHit], lookup: [String: Movie]) -> some View {
        let activeKeys = LibraryIndexer.shared.activeKeys

        return LazyVGrid(columns: gridColumns, spacing: 18) {
            ForEach(hits) { hit in
                let savedMovie = lookup[hit.id]
                let isInLibrary = savedMovie != nil
                let isIndexing = activeKeys.contains(hit.id) || (savedMovie?.isIndexing ?? false)

                SearchPosterTileView(
                    hit: hit,
                    savedMovie: savedMovie,
                    isInLibrary: isInLibrary,
                    isIndexing: isIndexing,
                    onTapTile: {
                        Haptics.light()
                        if isShowingSearchResults {
                            recordRecentSearch(trimmedQuery)
                        }
                        selectedHit = hit
                    },
                    onQuickAdd: {
                        quickAdd(hit: hit, existing: savedMovie)
                    }
                )
            }
        }
    }

    private func emptyStateCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(AppTheme.textTertiary)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.textPrimary)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - Actions & Networking
    private func quickAdd(hit: TMDBSearchHit, existing: Movie?) {
        if let existing {
            Haptics.light()
            selectedHit = hit
            _ = existing
            return
        }

        Haptics.medium()
        if isShowingSearchResults {
            recordRecentSearch(trimmedQuery)
        }
        _ = LibraryIndexer.shared.quickAdd(hit: hit, in: modelContext)
    }

    private func performDebouncedSearch() async {
        let currentQuery = trimmedQuery
        guard !currentQuery.isEmpty else {
            searchResults = []
            searchErrorMessage = nil
            isSearching = false
            return
        }

        isSearching = true
        searchErrorMessage = nil

        do {
            try await Task.sleep(for: .milliseconds(300))
        } catch {
            return
        }

        guard !Task.isCancelled else { return }

        do {
            let hits = try await tmdbService.searchMulti(
                query: currentQuery,
                filter: filter,
                apiKey: settings.cleanTMDBKey,
                language: settings.languageCode
            )
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.22)) {
                searchResults = hits
                isSearching = false
            }
        } catch {
            guard !Task.isCancelled else { return }
            searchErrorMessage = "Bitte Internetverbindung oder TMDB API-Key prüfen."
            isSearching = false
        }
    }

    private func loadTrending() async {
        isLoadingTrending = true
        do {
            let hits = try await tmdbService.fetchTrending(
                filter: filter,
                apiKey: settings.cleanTMDBKey,
                language: settings.languageCode
            )
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.22)) {
                trendingResults = hits
                isLoadingTrending = false
            }
        } catch {
            guard !Task.isCancelled else { return }
            isLoadingTrending = false
        }
    }

    // MARK: - Recent Searches Persistence
    private func recordRecentSearch(_ term: String) {
        let clean = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else { return }

        var items = recentSearches.filter { $0.caseInsensitiveCompare(clean) != .orderedSame }
        items.insert(clean, at: 0)
        if items.count > 10 {
            items = Array(items.prefix(10))
        }
        if let encoded = try? JSONEncoder().encode(items),
           let json = String(data: encoded, encoding: .utf8) {
            recentSearchesJSON = json
        }
    }

    private func clearRecentSearches() {
        recentSearchesJSON = "[]"
    }
}

// MARK: - 3-Column Search Poster Tile
private struct SearchPosterTileView: View {
    let hit: TMDBSearchHit
    let savedMovie: Movie?
    let isInLibrary: Bool
    let isIndexing: Bool
    let onTapTile: () -> Void
    let onQuickAdd: () -> Void

    private var displayScore: Double? {
        if let imdb = savedMovie?.imdbRating, imdb > 0 {
            return imdb
        }
        return hit.voteAverage > 0 ? hit.voteAverage : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topTrailing) {
                Button(action: onTapTile) {
                    Color.clear
                        .aspectRatio(2.0 / 3.0, contentMode: .fit)
                        .overlay {
                            CachedPosterView(
                                urlString: hit.posterURL,
                                fallbackTitle: hit.title,
                                cornerRadius: 10,
                                mediaType: hit.mediaType
                            )
                        }
                        .overlay(alignment: .topLeading) {
                            if hit.mediaType == .tv {
                                MediaTypeBadge(mediaType: .tv, compact: true)
                                    .padding(6)
                            }
                        }
                        .overlay(alignment: .bottomLeading) {
                            if let score = displayScore {
                                LinearGradient(
                                    colors: [.clear, Color.black.opacity(0.75)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                .frame(height: 36)
                                .frame(maxWidth: .infinity, alignment: .bottomLeading)
                                .overlay(alignment: .bottomLeading) {
                                    IMDbBadge(score: score, isEstimated: savedMovie?.imdbIsEstimated ?? true, compact: true)
                                        .padding(6)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                quickAddButton
                    .padding(6)
            }

            Button(action: onTapTile) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        if hit.releaseYear > 0 {
                            Text(String(hit.releaseYear))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textSecondary)
                                .lineLimit(1)
                        }

                        if let firstGenre = hit.genreNames.first, !firstGenre.isEmpty {
                            if hit.releaseYear > 0 {
                                Text("•")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.textTertiary)
                            }
                            Text(firstGenre)
                                .font(.caption2)
                                .foregroundStyle(AppTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .topLeading)
            }
            .buttonStyle(.plain)
        }
    }

    private var quickAddButton: some View {
        Button(action: onQuickAdd) {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.66))
                    .frame(width: 28, height: 28)

                if isIndexing {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                } else if isInLibrary {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(AppTheme.green)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.22), value: isInLibrary)
            .animation(.snappy(duration: 0.22), value: isIndexing)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isInLibrary ? "Bereits in der Bibliothek" : "Zur Bibliothek hinzufügen")
    }
}
