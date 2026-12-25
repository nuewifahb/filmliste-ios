import SwiftData
import SwiftUI
import UIKit

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var movies: [Movie]

    var onNavigateToAdd: (String) -> Void
    var onOpenSettings: () -> Void

    @State private var searchText: String = ""
    @State private var selectedFilter: HomeMovieFilter = .all
    @State private var selectedMovieForDetail: Movie?
    @FocusState private var isSearchFocused: Bool

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var filteredMovies: [Movie] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return movies.filter { movie in
            let matchesChip: Bool
            switch selectedFilter {
            case .all:
                matchesChip = true
            case .watchlist:
                matchesChip = movie.isWatchlist
            case .watched:
                matchesChip = movie.isWatched
            case .streaming:
                matchesChip = movie.hasStreaming
            case .favorites:
                matchesChip = movie.isFavorite
            }
            guard matchesChip else { return false }
            guard !query.isEmpty else { return true }

            return movie.title.lowercased().contains(query)
                || movie.originalTitle.lowercased().contains(query)
                || movie.director.lowercased().contains(query)
                || String(movie.releaseYear).contains(query)
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            CinemaTheme.ambientBackground

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    headerSection
                    searchAndActionRow
                    filterChipsRow

                    if filteredMovies.isEmpty {
                        emptyStateView
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredMovies) { movie in
                                Button {
                                    Haptics.light()
                                    selectedMovieForDetail = movie
                                } label: {
                                    MovieGridCardView(movie: movie)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    contextMenuItems(for: movie)
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 108)
            }

            floatingAddButton
                .padding(.trailing, 16)
                .padding(.bottom, 82)
        }
        .sheet(item: $selectedMovieForDetail) { movie in
            MovieDetailSheet(movie: movie)
        }
    }

    // MARK: - Header
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text("Meine Filme")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        Haptics.light()
                        isSearchFocused.toggle()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 38, height: 38)
                            .background(CinemaTheme.cardSurface, in: Circle())
                            .overlay(Circle().strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1))
                    }

                    Button {
                        Haptics.light()
                        onOpenSettings()
                    } label: {
                        Image(systemName: "person")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 38, height: 38)
                            .background(CinemaTheme.cardSurface, in: Circle())
                            .overlay(Circle().strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1))
                    }
                }
            }

            HStack(spacing: 5) {
                Text("\(movies.count) Filme • Auto-Indexiert")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(CinemaTheme.textSecondary)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.gold)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(CinemaTheme.cardSurface, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1)
            )
        }
    }

    // MARK: - Search & Auto-Index Bar
    private var searchAndActionRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(CinemaTheme.textMuted)

                TextField("Film suchen & sofort hinzufügen...", text: $searchText)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        if filteredMovies.isEmpty && !searchText.isEmpty {
                            onNavigateToAdd(searchText)
                        }
                    }

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(CinemaTheme.textMuted)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(CinemaTheme.inputSurface, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1)
            )

            Button {
                Haptics.light()
                onNavigateToAdd(searchText)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(CinemaTheme.inputSurface, in: Circle())
                    .overlay(Circle().strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1))
            }

            Button {
                Haptics.medium()
                onNavigateToAdd(searchText)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.gold)
                    Text("Auto-Index")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(CinemaTheme.inputSurface, in: Capsule(style: .continuous))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(CinemaTheme.borderMedium, lineWidth: 1)
                )
            }
        }
    }

    // MARK: - Filter Chips
    private var filterChipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeMovieFilter.allCases) { filter in
                    FilterChipView(
                        title: filter.rawValue,
                        isSelected: selectedFilter == filter
                    ) {
                        withAnimation(.snappy(duration: 0.2)) {
                            selectedFilter = filter
                        }
                    }
                }
            }
        }
    }

    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "film.stack")
                .font(.system(size: 34))
                .foregroundStyle(CinemaTheme.warmBronze.opacity(0.75))

            Text(searchText.isEmpty ? "Keine Filme in «\(selectedFilter.rawValue)»" : "Lokal nicht gefunden")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)

            if !searchText.isEmpty {
                Button {
                    Haptics.medium()
                    onNavigateToAdd(searchText)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .foregroundStyle(CinemaTheme.gold)
                        Text("«\(searchText)» per Auto-Index hinzufügen")
                            .fontWeight(.semibold)
                    }
                    .font(.system(size: 13.5))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(CinemaTheme.ctaTop, in: Capsule(style: .continuous))
                    .overlay(Capsule().strokeBorder(CinemaTheme.borderHighlight, lineWidth: 1))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 54)
        .cinemaCard(cornerRadius: 18)
    }

    // MARK: - Floating "+ Hinzufügen" Pill
    private var floatingAddButton: some View {
        Button {
            Haptics.medium()
            onNavigateToAdd(searchText)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text("Hinzufügen")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: Capsule(style: .continuous))
            .background(Color.black.opacity(0.45), in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quick Context Menu
    @ViewBuilder
    private func contextMenuItems(for movie: Movie) -> some View {
        Button {
            movie.isWatchlist.toggle()
            try? modelContext.save()
        } label: {
            Label(
                movie.isWatchlist ? "Aus Watchlist entfernen" : "Zur Watchlist",
                systemImage: movie.isWatchlist ? "bookmark.slash" : "bookmark.fill"
            )
        }

        Button {
            movie.isWatched.toggle()
            if movie.isWatched && movie.watchedDate == nil {
                movie.watchedDate = .now
            }
            try? modelContext.save()
        } label: {
            Label(
                movie.isWatched ? "Als ungesehen markieren" : "Als gesehen markieren",
                systemImage: movie.isWatched ? "eye.slash" : "eye.fill"
            )
        }

        Button {
            movie.isFavorite.toggle()
            try? modelContext.save()
        } label: {
            Label(
                movie.isFavorite ? "Favorit entfernen" : "Als Favorit markieren",
                systemImage: movie.isFavorite ? "heart.slash" : "heart.fill"
            )
        }

        if let firstMagnet = movie.magnetLinks.first {
            Button {
                UIPasteboard.general.string = firstMagnet.magnetURI
                Haptics.success()
            } label: {
                Label("Magnet-Link kopieren (\(firstMagnet.quality))", systemImage: "link")
            }
        }

        Divider()

        Button(role: .destructive) {
            modelContext.delete(movie)
            try? modelContext.save()
        } label: {
            Label("Film löschen", systemImage: "trash")
        }
    }
}
