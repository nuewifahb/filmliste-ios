import SwiftData
import SwiftUI

struct AddMovieView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Movie.addedAt, order: .reverse) private var existingMovies: [Movie]

    @Binding var incomingQuery: String
    var onOpenSettings: () -> Void

    @State private var coordinator = AutoIndexCoordinator()
    @State private var saveToWatchlist: Bool = true
    @State private var markAsWatched: Bool = false
    @State private var ownRating: Double? = 4.0
    @State private var savedBannerTitle: String?
    @State private var selectedRecentMovie: Movie?
    @FocusState private var searchFocused: Bool

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        ZStack {
            CinemaTheme.ambientBackground

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    headerSection
                    searchFieldSection

                    if coordinator.searchHits.count > 1 {
                        searchCandidatesRow
                    } else if coordinator.searchQuery.isEmpty {
                        quickSuggestionsRow
                    }

                    statusBannerRow

                    if let draft = activeDraft {
                        AutoIndexPreviewCard(
                            draft: draft,
                            isFetchingMagnets: coordinator.isFetchingMagnets,
                            magnetIndexerConfigured: settings.magnetConfiguration.isEnabled,
                            onAddManualMagnet: { manual in
                                if coordinator.selectedDraft != nil {
                                    coordinator.selectedDraft?.magnetLinks.insert(manual, at: 0)
                                } else {
                                    var seeded = draft
                                    seeded.magnetLinks.insert(manual, at: 0)
                                    coordinator.selectedDraft = seeded
                                }
                            },
                            onOpenSettings: onOpenSettings
                        )

                        addMovieCTAButton(for: draft)
                        optionsGroupCard
                    }

                    if !existingMovies.isEmpty {
                        recentlyAddedSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 104)
            }
        }
        .onAppear {
            consumeIncomingQueryIfNeeded()
        }
        .onChange(of: incomingQuery) { _, _ in
            consumeIncomingQueryIfNeeded()
        }
        .onChange(of: markAsWatched) { _, watched in
            if watched {
                saveToWatchlist = false
            }
        }
        .sheet(item: $selectedRecentMovie) { movie in
            MovieDetailSheet(movie: movie)
        }
    }

    private var activeDraft: IndexedMovieDraft? {
        coordinator.selectedDraft ?? SampleMovies.fallbackCatalog.first
    }

    private func consumeIncomingQueryIfNeeded() {
        let trimmed = incomingQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        coordinator.onQueryChanged(trimmed, settings: settings)
        incomingQuery = ""
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Film hinzufügen")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)

                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.gold)
                    Text("Live Auto-Indexierung aktiv")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(CinemaTheme.textSecondary)

                    if settings.magnetConfiguration.isEnabled {
                        Text("• Magnet aktiv")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(CinemaTheme.warmBronze)
                    }
                }
            }

            Spacer()

            Button {
                Haptics.light()
                onOpenSettings()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 38, height: 38)
                    .background(CinemaTheme.cardSurface, in: Circle())
                    .overlay(Circle().strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Highlighted Search Bar
    private var searchFieldSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(CinemaTheme.textSecondary)

            TextField(
                "Film suchen (z. B. Gladiator II)...",
                text: Binding(
                    get: { coordinator.searchQuery },
                    set: { coordinator.onQueryChanged($0, settings: settings) }
                )
            )
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white)
            .focused($searchFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)

            if !coordinator.searchQuery.isEmpty {
                Button {
                    coordinator.onQueryChanged("", settings: settings)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(CinemaTheme.inputSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(CinemaTheme.borderHighlight, lineWidth: 1.3)
        )
        .shadow(color: CinemaTheme.warmBronze.opacity(0.14), radius: 10, y: 2)
    }

    // MARK: - Multi-Hit Candidate Selector
    private var searchCandidatesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(coordinator.searchHits) { hit in
                    let isSelected = coordinator.selectedDraft?.id == hit.id
                    Button {
                        Haptics.light()
                        Task {
                            await coordinator.selectSearchHit(hit, settings: settings)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(hit.title)
                                .lineLimit(1)
                            Text("(\(String(hit.releaseYear)))")
                                .foregroundStyle(CinemaTheme.textMuted)
                        }
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .white : CinemaTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.15) : Color.white.opacity(0.04))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    isSelected ? CinemaTheme.borderHighlight : CinemaTheme.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Quick Suggestions when search field is empty
    private var quickSuggestionsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SampleMovies.fallbackCatalog.prefix(5)) { item in
                    let isSelected = activeDraft?.id == item.id
                    Button {
                        Haptics.light()
                        coordinator.onQueryChanged(item.title, settings: settings)
                    } label: {
                        Text(item.title)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .white : CinemaTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Auto-Index Status Bar
    private var statusBannerRow: some View {
        HStack(spacing: 8) {
            if coordinator.isSearching || coordinator.isIndexingDetail || coordinator.isFetchingMagnets {
                ProgressView()
                    .controlSize(.mini)
                    .tint(CinemaTheme.gold)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.warmBronze)
            }

            Text(savedBannerTitle ?? coordinator.statusMessage)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(savedBannerTitle != nil ? CinemaTheme.gold : CinemaTheme.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .frame(height: 36)
        .background(CinemaTheme.cardSurfaceSecondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Primary Save CTA Button
    private func addMovieCTAButton(for draft: IndexedMovieDraft) -> some View {
        let existing = existingMovies.first(where: { $0.tmdbID == draft.id })
        return Button {
            persistDraft(draft, existing: existing)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                Text(existing == nil
                     ? "Film zur Liste hinzufügen (Auto-Indexiert)"
                     : "In deiner Liste aktualisieren (Auto-Indexiert)")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                LinearGradient(
                    colors: [CinemaTheme.ctaTop, CinemaTheme.ctaBottom],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(CinemaTheme.borderHighlight, lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Watchlist / Watched / Rating Options Card
    private var optionsGroupCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .frame(width: 20)

                Text("In Watchlist speichern")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.white)

                Spacer()

                Toggle("", isOn: $saveToWatchlist)
                    .labelsHidden()
                    .tint(CinemaTheme.toggleGold)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)

            Divider().overlay(CinemaTheme.borderSubtle)

            HStack(spacing: 12) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .frame(width: 20)

                Text("Als bereits gesehen markieren")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.white)

                Spacer()

                Toggle("", isOn: $markAsWatched)
                    .labelsHidden()
                    .tint(CinemaTheme.toggleGold)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)

            Divider().overlay(CinemaTheme.borderSubtle)

            HStack(spacing: 12) {
                Image(systemName: "star.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .frame(width: 20)

                Text("Eigene Bewertung abgeben:")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Spacer()

                InteractiveStarRatingView(rating: $ownRating, starSize: 18, spacing: 4)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
        }
        .cinemaCard(cornerRadius: 16)
    }

    // MARK: - "Zuletzt hinzugefügt & indiziert" Strip
    private var recentlyAddedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zuletzt hinzugefügt & indiziert")
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(.white)
                .padding(.top, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(existingMovies.prefix(8)) { movie in
                        Button {
                            Haptics.light()
                            selectedRecentMovie = movie
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Rectangle()
                                    .fill(CinemaTheme.cardSurfaceSecondary)
                                    .frame(width: 124, height: 82)
                                    .overlay {
                                        CachedPosterView(
                                            urlString: movie.backdropURL.isEmpty ? movie.posterURL : movie.backdropURL,
                                            fallbackTitle: movie.title,
                                            cornerRadius: 10
                                        )
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Text(movie.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                Text(String(movie.releaseYear))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(CinemaTheme.textSecondary)
                            }
                            .padding(8)
                            .frame(width: 140, alignment: .leading)
                            .cinemaCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Save / Upsert into SwiftData
    private func persistDraft(_ draft: IndexedMovieDraft, existing: Movie?) {
        Haptics.success()
        searchFocused = false

        if let existing {
            existing.title = draft.title
            existing.originalTitle = draft.originalTitle
            existing.releaseYear = draft.releaseYear
            existing.runtimeMinutes = draft.runtimeMinutes
            existing.overview = draft.overview
            if !draft.posterURL.isEmpty { existing.posterURL = draft.posterURL }
            if !draft.backdropURL.isEmpty { existing.backdropURL = draft.backdropURL }
            existing.director = draft.director
            existing.imdbID = draft.imdbID ?? existing.imdbID
            existing.imdbRating = draft.imdbRating ?? existing.imdbRating
            existing.tmdbRatingPercent = draft.tmdbRatingPercent ?? existing.tmdbRatingPercent
            existing.communityFiveStarScore = draft.communityFiveStarScore
            existing.genres = draft.genres
            existing.cast = draft.cast
            existing.streamingProviders = draft.streamingProviders
            if !draft.magnetLinks.isEmpty {
                existing.magnetLinks = draft.magnetLinks
            }
            existing.isWatchlist = saveToWatchlist
            existing.isWatched = markAsWatched
            if markAsWatched && existing.watchedDate == nil {
                existing.watchedDate = .now
            }
            if let ownRating {
                existing.userRating = ownRating
            }
        } else {
            let newMovie = draft.toMovie(
                isWatchlist: saveToWatchlist,
                isWatched: markAsWatched,
                watchedDate: markAsWatched ? .now : nil,
                userRating: markAsWatched ? ownRating : nil
            )
            modelContext.insert(newMovie)
        }

        try? modelContext.save()
        withAnimation(.easeInOut(duration: 0.2)) {
            savedBannerTitle = "✓ «\(draft.title)» lokal gespeichert!"
        }
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            await MainActor.run {
                if savedBannerTitle?.contains(draft.title) == true {
                    savedBannerTitle = nil
                }
            }
        }
    }
}
