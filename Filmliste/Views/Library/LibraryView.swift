import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var allItems: [Movie]

    @AppStorage(AppSettings.StorageKeys.libraryViewMode)
    private var viewModeRaw: String = LibraryViewMode.grid.rawValue

    @AppStorage(AppSettings.StorageKeys.librarySort)
    private var sortRaw: String = LibrarySort.recentlyAdded.rawValue

    @AppStorage(AppSettings.StorageKeys.librarySelectedStatusFilter)
    private var selectedStatusRaw: String = LibraryStatus.all.rawValue

    @AppStorage(AppSettings.StorageKeys.libraryMediaTypeFilter)
    private var mediaTypeFilterRaw: String = MediaTypeFilter.all.rawValue

    @Namespace private var zoomNamespace

    @State private var searchQuery: String = ""
    @State private var selectedProviders: Set<String> = []
    @State private var selectedGenres: Set<String> = []
    @State private var isShowingFilterSheet = false
    @State private var itemToDelete: Movie?

    private var selectedStatus: LibraryStatus {
        get { LibraryStatus.fromStored(selectedStatusRaw) }
        nonmutating set { selectedStatusRaw = newValue.rawValue }
    }

    private var filterState: LibraryFilterState {
        LibraryFilterState(
            mediaType: MediaTypeFilter.fromStored(mediaTypeFilterRaw),
            providers: selectedProviders,
            genres: selectedGenres
        )
    }

    private var filterStateBinding: Binding<LibraryFilterState> {
        Binding(
            get: {
                LibraryFilterState(
                    mediaType: MediaTypeFilter.fromStored(mediaTypeFilterRaw),
                    providers: selectedProviders,
                    genres: selectedGenres
                )
            },
            set: { updated in
                mediaTypeFilterRaw = updated.mediaType.rawValue
                selectedProviders = updated.providers
                selectedGenres = updated.genres
            }
        )
    }

    private func resetAllFacets() {
        mediaTypeFilterRaw = MediaTypeFilter.all.rawValue
        selectedProviders.removeAll()
        selectedGenres.removeAll()
    }

    private var viewMode: LibraryViewMode {
        LibraryViewMode(rawValue: viewModeRaw) ?? .grid
    }

    private var currentSort: LibrarySort {
        LibrarySort(rawValue: sortRaw) ?? .recentlyAdded
    }

    private var isSortCustom: Bool {
        currentSort != .recentlyAdded
    }

    private var filteredItems: [Movie] {
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

        let matched = allItems.filter { item in
            guard selectedStatus.matches(item) else { return false }
            guard filterState.matches(item) else { return false }

            if !trimmedQuery.isEmpty {
                let matchesTitle = item.title.localizedCaseInsensitiveContains(trimmedQuery)
                    || item.originalTitle.localizedCaseInsensitiveContains(trimmedQuery)
                    || item.director.localizedCaseInsensitiveContains(trimmedQuery)
                    || item.genreKey.localizedCaseInsensitiveContains(trimmedQuery)
                guard matchesTitle else { return false }
            }
            return true
        }

        return currentSort.sort(matched)
    }

    private let gridColumns: [GridItem] = [
        GridItem(.flexible(), spacing: 14, alignment: .top),
        GridItem(.flexible(), spacing: 14, alignment: .top)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if viewMode == .grid {
                    gridBody
                } else {
                    listBody
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.tabLibrary)
            .toolbar(.visible, for: .tabBar)
            .searchable(
                text: $searchQuery,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: L10n.librarySearchPrompt
            )
            .toolbar {
                // Separate ToolbarItems so iOS 26 styles all 3 controls identically with native Liquid Glass
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.selection()
                        let next: LibraryViewMode = viewMode == .grid ? .list : .grid
                        withAnimation(.snappy(duration: 0.22)) {
                            viewModeRaw = next.rawValue
                        }
                    } label: {
                        Image(systemName: viewMode == .grid ? LibraryViewMode.list.symbol : LibraryViewMode.grid.symbol)
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .accessibilityLabel(viewMode == .grid ? L10n.switchToList : L10n.switchToGrid)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(L10n.sorting, selection: $sortRaw) {
                            ForEach(LibrarySort.allCases) { option in
                                Label(option.localizedTitle, systemImage: option.symbol)
                                    .tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .foregroundStyle(isSortCustom ? AppTheme.accent : AppTheme.textPrimary)
                    }
                    .accessibilityLabel(L10n.sort)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        isShowingFilterSheet = true
                    } label: {
                        Image(
                            systemName: filterState.isActive
                                ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease"
                        )
                        .foregroundStyle(filterState.isActive ? AppTheme.accent : AppTheme.textPrimary)
                    }
                    .accessibilityLabel(
                        filterState.isActive
                            ? "\(L10n.filter) (\(filterState.activeCount))"
                            : L10n.filter
                    )
                }
            }
            .sheet(isPresented: $isShowingFilterSheet) {
                LibraryFilterSheet(filterState: filterStateBinding, libraryItems: allItems)
            }
            .confirmationDialog(
                L10n.deleteEntryTitle,
                isPresented: Binding(
                    get: { itemToDelete != nil },
                    set: { if !$0 { itemToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = itemToDelete {
                    Button(L10n.deleteEntryAction(target.title), role: .destructive) {
                        deleteItem(target)
                        itemToDelete = nil
                    }
                }
                Button(L10n.cancel, role: .cancel) {
                    itemToDelete = nil
                }
            } message: {
                Text(L10n.deleteEntryMessage)
            }
        }
    }

    // MARK: - Floating Liquid Glass Status Bar
    private var statusPillsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(LibraryStatus.allCases) { status in
                        let isSelected = selectedStatus == status
                        Button {
                            Haptics.selection()
                            withAnimation(.snappy(duration: 0.2)) {
                                selectedStatus = status
                            }
                        } label: {
                            Text(status.localizedTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .floatingGlassCapsule(isSelected: isSelected, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }

                    if filterState.isActive {
                        Button {
                            Haptics.light()
                            withAnimation(.snappy(duration: 0.2)) {
                                resetAllFacets()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("\(L10n.filter) (\(filterState.activeCount))")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(AppTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .floatingGlassCapsule(isSelected: false, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
    }

    // MARK: - 2-Column Grid Mode
    private var gridBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                statusPillsBar

                if filteredItems.isEmpty {
                    emptyStateView
                        .padding(.top, 48)
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 20) {
                        ForEach(filteredItems) { item in
                            let transitionID = "lib-grid-\(item.id.uuidString)"
                            NavigationLink {
                                MediaDetailView(movie: item)
                                    .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
                            } label: {
                                LibraryGridTileView(item: item)
                                    .matchedTransitionSource(id: transitionID, in: zoomNamespace)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                itemContextMenu(for: item)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
    }

    // MARK: - Crisp List Mode
    private var listBody: some View {
        List {
            Section {
                statusPillsBar
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if filteredItems.isEmpty {
                Section {
                    emptyStateView
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 44)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            } else {
                Section {
                    ForEach(filteredItems) { item in
                        let transitionID = "lib-list-\(item.id.uuidString)"
                        ZStack {
                            NavigationLink {
                                MediaDetailView(movie: item)
                                    .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
                            } label: {
                                EmptyView()
                            }
                            .opacity(0)

                            LibraryListRowView(item: item)
                                .matchedTransitionSource(id: transitionID, in: zoomNamespace)
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(AppTheme.background)
                        .listRowSeparatorTint(AppTheme.surfaceElevated)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                toggleWatched(item)
                            } label: {
                                Label(
                                    item.isWatched ? L10n.watchlist : L10n.watched,
                                    systemImage: item.isWatched ? "bookmark.fill" : "checkmark.circle.fill"
                                )
                            }
                            .tint(AppTheme.accent)

                            Button {
                                toggleFavorite(item)
                            } label: {
                                Label(
                                    L10n.favorite,
                                    systemImage: item.isFavorite ? "heart.slash.fill" : "heart.fill"
                                )
                            }
                            .tint(AppTheme.favorite)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                itemToDelete = item
                            } label: {
                                Label(L10n.delete, systemImage: "trash")
                            }
                        }
                        .contextMenu {
                            itemContextMenu(for: item)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Shared Context Menu & Empty State
    @ViewBuilder
    private func itemContextMenu(for item: Movie) -> some View {
        Button {
            toggleWatched(item)
        } label: {
            Label(
                item.isWatched ? L10n.moveToWatchlist : L10n.markWatched,
                systemImage: item.isWatched ? "bookmark" : "checkmark.circle"
            )
        }

        Button {
            toggleFavorite(item)
        } label: {
            Label(
                item.isFavorite ? L10n.removeFromFavorites : L10n.addToFavorites,
                systemImage: item.isFavorite ? "heart.slash" : "heart"
            )
        }

        Button {
            Task {
                await LibraryIndexer.shared.refreshMetadata(for: item, includeMagnets: true, in: modelContext)
            }
        } label: {
            Label(L10n.refreshMetadata, systemImage: "arrow.clockwise")
        }

        Divider()

        Button(role: .destructive) {
            itemToDelete = item
        } label: {
            Label(L10n.delete, systemImage: "trash")
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: allItems.isEmpty ? "film.stack" : "magnifyingglass")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(AppTheme.textTertiary)

            Text(allItems.isEmpty ? L10n.emptyLibraryTitle : L10n.noMatches)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            Text(allItems.isEmpty ? L10n.emptyLibraryMessage : L10n.emptyFilterMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if filterState.isActive || selectedStatus != .all || !searchQuery.isEmpty {
                Button {
                    Haptics.light()
                    withAnimation(.snappy(duration: 0.2)) {
                        resetAllFacets()
                        selectedStatus = .all
                        searchQuery = ""
                    }
                } label: {
                    Text(L10n.resetAllFilters)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(AppTheme.accent, in: Capsule(style: .continuous))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Mutations
    private func toggleWatched(_ item: Movie) {
        Haptics.medium()
        withAnimation(.snappy(duration: 0.2)) {
            item.isWatched.toggle()
            if item.isWatched {
                item.isWatchlist = false
            } else {
                item.isWatchlist = true
            }
            try? modelContext.save()
        }
    }

    private func toggleFavorite(_ item: Movie) {
        Haptics.light()
        withAnimation(.snappy(duration: 0.2)) {
            item.isFavorite.toggle()
            try? modelContext.save()
        }
    }

    private func deleteItem(_ item: Movie) {
        Haptics.medium()
        withAnimation(.snappy(duration: 0.2)) {
            modelContext.delete(item)
            try? modelContext.save()
        }
    }
}
