import SwiftUI
import SwiftData

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var allItems: [Movie]

    @AppStorage(AppSettings.StorageKeys.libraryViewMode)
    private var viewModeRaw: String = LibraryViewMode.grid.rawValue

    @AppStorage(AppSettings.StorageKeys.librarySort)
    private var sortRaw: String = LibrarySort.recentlyAdded.rawValue

    @State private var searchQuery: String = ""
    @State private var selectedStatus: LibraryStatus = .all
    @State private var filterState = LibraryFilterState()
    @State private var isShowingFilterSheet = false
    @State private var itemToDelete: Movie?

    private var viewMode: LibraryViewMode {
        LibraryViewMode(rawValue: viewModeRaw) ?? .grid
    }

    private var currentSort: LibrarySort {
        LibrarySort(rawValue: sortRaw) ?? .recentlyAdded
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
            .navigationTitle("Bibliothek")
            .searchable(
                text: $searchQuery,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Bibliothek durchsuchen"
            )
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // 1) View Mode Toggle (Grid / List)
                    Button {
                        Haptics.selection()
                        let next: LibraryViewMode = viewMode == .grid ? .list : .grid
                        withAnimation(.snappy(duration: 0.22)) {
                            viewModeRaw = next.rawValue
                        }
                    } label: {
                        Image(systemName: viewMode == .grid ? LibraryViewMode.list.symbol : LibraryViewMode.grid.symbol)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .accessibilityLabel(viewMode == .grid ? "Zur Listenansicht wechseln" : "Zur Rasteransicht wechseln")

                    // 2) Filter & Sort Control Group
                    HStack(spacing: 14) {
                        Menu {
                            Picker("Sortierung", selection: $sortRaw) {
                                ForEach(LibrarySort.allCases) { option in
                                    Label(option.label, systemImage: option.symbol)
                                        .tag(option.rawValue)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                        .accessibilityLabel("Sortieren")

                        Button {
                            Haptics.light()
                            isShowingFilterSheet = true
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: filterState.isActive
                                      ? "line.3.horizontal.decrease.circle.fill"
                                      : "line.3.horizontal.decrease.circle")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(filterState.isActive ? AppTheme.accent : AppTheme.textPrimary)

                                if filterState.activeCount > 0 {
                                    Text("\(filterState.activeCount)")
                                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.black)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(AppTheme.accent, in: Capsule())
                                        .offset(x: 6, y: -5)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                        }
                        .accessibilityLabel(filterState.isActive ? "Filter (\(filterState.activeCount) aktiv)" : "Filter öffnen")
                    }
                }
            }
            .sheet(isPresented: $isShowingFilterSheet) {
                LibraryFilterSheet(filterState: $filterState, libraryItems: allItems)
            }
            .confirmationDialog(
                "Eintrag löschen?",
                isPresented: Binding(
                    get: { itemToDelete != nil },
                    set: { if !$0 { itemToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = itemToDelete {
                    Button("«\(target.title)» löschen", role: .destructive) {
                        deleteItem(target)
                        itemToDelete = nil
                    }
                }
                Button("Abbrechen", role: .cancel) {
                    itemToDelete = nil
                }
            } message: {
                Text("Dieser Eintrag wird dauerhaft aus deiner Bibliothek entfernt.")
            }
        }
    }

    // MARK: - Quick Status Bar
    private var statusPillsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryStatus.allCases) { status in
                    let isSelected = selectedStatus == status
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.2)) {
                            selectedStatus = status
                        }
                    } label: {
                        Text(status.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7.5)
                            .background(
                                isSelected ? Color.white : AppTheme.surfaceElevated,
                                in: Capsule(style: .continuous)
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }

                if filterState.isActive {
                    Button {
                        Haptics.light()
                        withAnimation(.snappy(duration: 0.2)) {
                            filterState.reset()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Filter zurücksetzen")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .background(
                            AppTheme.surfaceElevated,
                            in: Capsule(style: .continuous)
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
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
                            NavigationLink {
                                MediaDetailView(movie: item)
                            } label: {
                                LibraryGridTileView(item: item)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                itemContextMenu(for: item)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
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
                        ZStack {
                            NavigationLink {
                                MediaDetailView(movie: item)
                            } label: {
                                EmptyView()
                            }
                            .opacity(0)

                            LibraryListRowView(item: item)
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(AppTheme.background)
                        .listRowSeparatorTint(AppTheme.surfaceElevated)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                toggleWatched(item)
                            } label: {
                                Label(
                                    item.isWatched ? "Watchlist" : "Gesehen",
                                    systemImage: item.isWatched ? "bookmark.fill" : "checkmark.circle.fill"
                                )
                            }
                            .tint(AppTheme.accent)

                            Button {
                                toggleFavorite(item)
                            } label: {
                                Label(
                                    "Favorit",
                                    systemImage: item.isFavorite ? "heart.slash.fill" : "heart.fill"
                                )
                            }
                            .tint(AppTheme.favorite)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                itemToDelete = item
                            } label: {
                                Label("Löschen", systemImage: "trash")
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
                item.isWatched ? "Auf Watchlist setzen" : "Als gesehen markieren",
                systemImage: item.isWatched ? "bookmark" : "checkmark.circle"
            )
        }

        Button {
            toggleFavorite(item)
        } label: {
            Label(
                item.isFavorite ? "Aus Favoriten entfernen" : "Zu Favoriten hinzufügen",
                systemImage: item.isFavorite ? "heart.slash" : "heart"
            )
        }

        Button {
            Task {
                await LibraryIndexer.shared.refreshMetadata(for: item, includeMagnets: true, in: modelContext)
            }
        } label: {
            Label("Metadaten aktualisieren", systemImage: "arrow.clockwise")
        }

        Divider()

        Button(role: .destructive) {
            itemToDelete = item
        } label: {
            Label("Löschen", systemImage: "trash")
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: allItems.isEmpty ? "film.stack" : "magnifyingglass")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(AppTheme.textTertiary)

            Text(emptyTitle)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            Text(emptyMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if filterState.isActive || selectedStatus != .all || !searchQuery.isEmpty {
                Button {
                    Haptics.light()
                    withAnimation(.snappy(duration: 0.2)) {
                        filterState.reset()
                        selectedStatus = .all
                        searchQuery = ""
                    }
                } label: {
                    Text("Alle Filter zurücksetzen")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.white, in: Capsule(style: .continuous))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyTitle: String {
        if allItems.isEmpty {
            return "Deine Bibliothek ist leer"
        }
        return "Keine Treffer"
    }

    private var emptyMessage: String {
        if allItems.isEmpty {
            return "Wechsle zum Tab «Suche», um Filme und Serien mit einem Tippen hinzuzufügen."
        }
        return "Passe deine Suche oder die ausgewählten Filter an."
    }

    // MARK: - Mutations
    private func toggleWatched(_ item: Movie) {
        Haptics.medium()
        withAnimation(.snappy(duration: 0.2)) {
            item.isWatched.toggle()
            if item.isWatched {
                if item.watchedDate == nil {
                    item.watchedDate = .now
                }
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
