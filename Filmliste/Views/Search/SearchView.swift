import SwiftData
import SwiftUI

struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var libraryItems: [Movie]

    @Bindable private var settings = AppSettings.shared
    @AppStorage(AppSettings.StorageKeys.recentSearches) private var recentSearchesJSON: String = "[]"

    @Namespace private var zoomNamespace

    @State private var query: String = ""
    @State private var filter: MediaTypeFilter = .all
    @State private var searchResults: [TMDBSearchHit] = []
    @State private var trendingResults: [TMDBSearchHit] = []
    @State private var isSearching: Bool = false
    @State private var isLoadingTrending: Bool = false
    @State private var searchErrorMessage: String?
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
            .navigationTitle(L10n.tabSearch)
            .navigationBarTitleDisplayMode(.large)
            // Default placement lets iOS 26 morph the detached search circle into a bottom-anchored Liquid Glass search bar
            .searchable(text: $query, prompt: L10n.searchPrompt)
            .onSubmit(of: .search) {
                recordRecentSearch(trimmedQuery)
            }
            .task(id: "\(trimmedQuery)|\(filter.rawValue)|\(settings.cleanTMDBKey)|\(settings.languageCode)") {
                await performDebouncedSearch()
            }
            .task(id: "trending|\(filter.rawValue)|\(settings.cleanTMDBKey)|\(settings.languageCode)") {
                await loadTrending()
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }

    // MARK: - Media Type Filter
    private var filterPickerSection: some View {
        Picker(L10n.mediaType, selection: $filter) {
            ForEach(MediaTypeFilter.allCases) { option in
                Text(option.localizedTitle)
                    .tag(option)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: filter) { _, _ in
            Haptics.selection()
        }
    }

    // MARK: - Non-Intrusive Offline Banner
    private var offlineBanner: some View {
        Button {
            Haptics.light()
            showingSettings = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.accent)

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.offlineCatalogTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)
                    Text(L10n.offlineCatalogSubtitle)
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
                Text(L10n.searchResults)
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
                    title: L10n.searchFailed,
                    subtitle: searchErrorMessage
                )
            } else if searchResults.isEmpty && !isSearching {
                emptyStateCard(
                    icon: "magnifyingglass",
                    title: L10n.noMatches,
                    subtitle: L10n.searchEmptySubtitle
                )
            } else {
                posterGrid(hits: searchResults, lookup: lookup, prefix: "search")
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
                    Text(L10n.weeklyTrending)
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
                        title: L10n.noTrendingTitle,
                        subtitle: L10n.noTrendingSubtitle
                    )
                } else {
                    posterGrid(hits: trendingResults, lookup: lookup, prefix: "trend")
                }
            }
        }
    }

    private var recentSearchesBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.recentSearches)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)

                Spacer()

                Button {
                    Haptics.light()
                    clearRecentSearches()
                } label: {
                    Text(L10n.clear)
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

    // MARK: - 3-Column Poster Grid with Native Zoom Navigation
    private func posterGrid(hits: [TMDBSearchHit], lookup: [String: Movie], prefix: String) -> some View {
        let activeKeys = LibraryIndexer.shared.activeKeys

        return LazyVGrid(columns: gridColumns, spacing: 18) {
            ForEach(hits) { hit in
                let savedMovie = lookup[hit.id]
                let isInLibrary = savedMovie != nil
                let isIndexing = activeKeys.contains(hit.id) || (savedMovie?.isIndexing ?? false)
                let transitionID = "\(prefix)-\(hit.id)"

                ZStack(alignment: .topTrailing) {
                    NavigationLink {
                        if let savedMovie {
                            MediaDetailView(
                                movie: savedMovie,
                                zoomSourceID: transitionID,
                                zoomNamespace: zoomNamespace
                            )
                        } else {
                            MediaDetailView(
                                draft: hit.toMinimalDraft(),
                                zoomSourceID: transitionID,
                                zoomNamespace: zoomNamespace
                            )
                        }
                    } label: {
                        SearchPosterTileContent(
                            hit: hit,
                            savedMovie: savedMovie
                        )
                        .matchedTransitionSource(id: transitionID, in: zoomNamespace)
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded {
                        if isShowingSearchResults {
                            recordRecentSearch(trimmedQuery)
                        }
                    })

                    // Sibling high-contrast dark Liquid Glass + / ✓ overlay button
                    quickAddOverlayButton(
                        isInLibrary: isInLibrary,
                        isIndexing: isIndexing
                    ) {
                        quickAdd(hit: hit, existing: savedMovie)
                    }
                    .padding(6)
                }
            }
        }
    }

    private func quickAddOverlayButton(
        isInLibrary: Bool,
        isIndexing: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if isIndexing {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                        .frame(width: 28, height: 28)
                        .posterOverlayClearGlassCircle(backingOpacity: 0.64)
                } else if isInLibrary {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12.5, weight: .black))
                        .foregroundStyle(Color.black)
                        .frame(width: 28, height: 28)
                        .background(AppTheme.accent, in: Circle())
                        .shadow(color: Color.black.opacity(0.35), radius: 5, y: 2)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 28, height: 28)
                        .posterOverlayClearGlassCircle(backingOpacity: 0.64)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: isInLibrary)
            .animation(.snappy(duration: 0.2), value: isIndexing)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isInLibrary ? L10n.inLibraryA11y : L10n.addToLibraryA11y)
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
        guard existing == nil else {
            Haptics.light()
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
            searchErrorMessage = L10n.searchFailedSubtitle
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

// MARK: - 3-Column Search Poster Tile Content
private struct SearchPosterTileContent: View {
    let hit: TMDBSearchHit
    let savedMovie: Movie?

    private var verifiedIMDb: Double? {
        savedMovie?.verifiedIMDbRating
    }

    private var honestTMDB: Double? {
        if let saved = savedMovie?.displayTMDBRating, saved > 0 {
            return saved
        }
        if hit.voteCount > 0 && hit.voteAverage > 0 {
            return (hit.voteAverage * 10.0).rounded() / 10.0
        }
        return nil
    }

    private var subtitleText: String {
        var parts: [String] = []
        if hit.releaseYear > 0 {
            parts.append(String(hit.releaseYear))
        }
        if let firstGenre = hit.genreNames.first, !firstGenre.isEmpty {
            parts.append(L10n.compactGenre(firstGenre))
        }
        if parts.isEmpty {
            return "—"
        }
        return parts.joined(separator: " • ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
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
                    if (verifiedIMDb ?? 0) > 0 || (honestTMDB ?? 0) > 0 {
                        LinearGradient(
                            colors: [.clear, Color.black.opacity(0.78)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 36)
                        .frame(maxWidth: .infinity, alignment: .bottomLeading)
                        .overlay(alignment: .bottomLeading) {
                            MediaScoreBadge(
                                imdbScore: verifiedIMDb,
                                tmdbScore: honestTMDB,
                                compact: true
                            )
                            .padding(6)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            // Fixed 34pt footer with "—" fallback so incomplete rows never shift alignment
            VStack(alignment: .leading, spacing: 2) {
                Text(hit.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                Text(subtitleText)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)
            }
            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34, alignment: .topLeading)
        }
        .contentShape(Rectangle())
    }
}
