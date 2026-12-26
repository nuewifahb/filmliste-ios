import SwiftUI
import SwiftData

struct MediaDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Query private var allLibraryItems: [Movie]

    private let explicitMovie: Movie?
    private let initialDraft: IndexedMediaDraft?

    @State private var draftState: IndexedMediaDraft?
    @State private var isLoadingDraftDetails = false
    @State private var isRefreshingMagnets = false
    @State private var isRefreshingMetadata = false
    @State private var isShowingDeleteConfirmation = false
    @State private var overviewExpanded = false

    init(movie: Movie) {
        self.explicitMovie = movie
        self.initialDraft = nil
        self._draftState = State(initialValue: nil)
    }

    init(draft: IndexedMediaDraft) {
        self.explicitMovie = nil
        self.initialDraft = draft
        self._draftState = State(initialValue: draft)
    }

    /// Resolves either the explicitly passed `Movie` or a matching saved `Movie` in SwiftData (`tmdbID + mediaType`).
    private var resolvedMovie: Movie? {
        if let explicitMovie {
            return explicitMovie
        }
        guard let draft = draftState ?? initialDraft, draft.id > 0 else {
            return nil
        }
        return allLibraryItems.first { item in
            item.tmdbID == draft.id && item.mediaType == draft.mediaType
        }
    }

    private var activeDraft: IndexedMediaDraft? {
        draftState ?? initialDraft
    }

    // MARK: - Unified Display Accessors
    private var mediaType: MediaType {
        resolvedMovie?.mediaType ?? activeDraft?.mediaType ?? .movie
    }

    private var isSeries: Bool {
        mediaType == .tv
    }

    private var titleText: String {
        resolvedMovie?.title ?? activeDraft?.title ?? ""
    }

    private var originalTitleText: String {
        resolvedMovie?.originalTitle ?? activeDraft?.originalTitle ?? ""
    }

    private var showOriginalTitle: Bool {
        let orig = originalTitleText.trimmingCharacters(in: .whitespacesAndNewlines)
        let curr = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !orig.isEmpty && orig.caseInsensitiveCompare(curr) != .orderedSame
    }

    private var posterURL: String {
        resolvedMovie?.posterURL ?? activeDraft?.posterURL ?? ""
    }

    private var backdropURL: String {
        let bd = resolvedMovie?.backdropURL ?? activeDraft?.backdropURL ?? ""
        return bd.isEmpty ? posterURL : bd
    }

    private var yearText: String {
        if let movie = resolvedMovie {
            return movie.yearText
        }
        guard let draft = activeDraft, draft.releaseYear > 0 else { return "" }
        guard draft.mediaType == .tv else { return "\(draft.releaseYear)" }
        if let end = draft.endYear, end > 0 {
            return end == draft.releaseYear ? "\(draft.releaseYear)" : "\(draft.releaseYear)–\(end)"
        }
        return draft.seriesStatus == "Laufend" ? "\(draft.releaseYear)–" : "\(draft.releaseYear)"
    }

    private var runtimeText: String {
        if let movie = resolvedMovie {
            return movie.formattedRuntime
        }
        guard let mins = activeDraft?.runtimeMinutes, mins > 0 else { return "" }
        return isSeries ? "Ø \(mins) Min." : Movie.formatMinutes(mins)
    }

    private var imdbRating: Double? {
        resolvedMovie?.imdbRating ?? activeDraft?.imdbRating
    }

    private var imdbIsEstimated: Bool {
        resolvedMovie?.imdbIsEstimated ?? activeDraft?.imdbIsEstimated ?? false
    }

    private var tmdbPercent: Int? {
        resolvedMovie?.tmdbRatingPercent ?? activeDraft?.tmdbRatingPercent
    }

    private var genres: [String] {
        if let movie = resolvedMovie {
            return movie.genres
        }
        return GenreCatalog.normalize(activeDraft?.genres ?? [])
    }

    private var overviewText: String {
        resolvedMovie?.overview ?? activeDraft?.overview ?? ""
    }

    private var directorText: String {
        resolvedMovie?.director ?? activeDraft?.director ?? ""
    }

    private var creatorsList: [String] {
        resolvedMovie?.creators ?? activeDraft?.creators ?? []
    }

    private var castList: [String] {
        resolvedMovie?.cast ?? activeDraft?.cast ?? []
    }

    private var seriesStatusText: String {
        resolvedMovie?.seriesStatus ?? activeDraft?.seriesStatus ?? ""
    }

    private var seriesSummaryText: String {
        if let movie = resolvedMovie {
            return movie.seriesSummary
        }
        guard let draft = activeDraft else { return "" }
        var parts: [String] = []
        if draft.numberOfSeasons > 0 {
            parts.append(draft.numberOfSeasons == 1 ? "1 Staffel" : "\(draft.numberOfSeasons) Staffeln")
        }
        if draft.numberOfEpisodes > 0 {
            parts.append(draft.numberOfEpisodes == 1 ? "1 Episode" : "\(draft.numberOfEpisodes) Episoden")
        }
        return parts.joined(separator: " • ")
    }

    private var seasonsList: [SeasonInfo] {
        let raw = resolvedMovie?.seasons ?? activeDraft?.seasons ?? []
        return raw.filter { $0.number > 0 }.sorted { $0.number < $1.number }
    }

    private var trailerKey: String? {
        resolvedMovie?.trailerKey ?? activeDraft?.trailerKey
    }

    private var streamingProviders: [StreamingProvider] {
        resolvedMovie?.streamingProviders ?? activeDraft?.streamingProviders ?? []
    }

    private var isIndexingNow: Bool {
        if isLoadingDraftDetails || isRefreshingMetadata { return true }
        if let movie = resolvedMovie {
            if movie.isIndexing { return true }
            if let key = movie.libraryKey, LibraryIndexer.shared.activeKeys.contains(key) {
                return true
            }
        }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heroHeader

                VStack(alignment: .leading, spacing: 20) {
                    // Quick Actions / Add to Library
                    if let movie = resolvedMovie {
                        savedTrackingSection(movie: movie)
                    } else {
                        unsavedDraftCTASection
                    }

                    // TV Series Info & Interactive Season Progress Tracker
                    if isSeries {
                        seriesDetailsSection
                    }

                    // Genres & Overview
                    if !genres.isEmpty || !overviewText.isEmpty || !directorText.isEmpty || !creatorsList.isEmpty || !castList.isEmpty {
                        synopsisAndCreditsCard
                    }

                    // Personal Rating (1.0 - 10.0 in 0.5 steps) & Note (when saved)
                    if let movie = resolvedMovie {
                        personalReviewSection(movie: movie)
                    }

                    // Swiss Streaming Availability
                    streamingSection

                    // Magnet Links Section
                    magnetLinksSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    if isIndexingNow {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    }

                    if let movie = resolvedMovie {
                        Menu {
                            Button {
                                refreshSavedMovie(movie)
                            } label: {
                                Label("Metadaten & Streams aktualisieren", systemImage: "arrow.clockwise")
                            }

                            if let key = trailerKey, !key.isEmpty,
                               let youtubeURL = URL(string: "https://www.youtube.com/watch?v=\(key)") {
                                Button {
                                    openURL(youtubeURL)
                                } label: {
                                    Label("Trailer auf YouTube öffnen", systemImage: "play.rectangle")
                                }
                            }

                            if let imdbID = movie.imdbID, !imdbID.isEmpty,
                               let imdbURL = URL(string: "https://www.imdb.com/title/\(imdbID)/") {
                                Button {
                                    openURL(imdbURL)
                                } label: {
                                    Label("Auf IMDb öffnen", systemImage: "safari")
                                }
                            }

                            Divider()

                            Button(role: .destructive) {
                                isShowingDeleteConfirmation = true
                            } label: {
                                Label("Aus Bibliothek löschen", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Eintrag löschen?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            if let movie = resolvedMovie {
                Button("«\(movie.title)» löschen", role: .destructive) {
                    Haptics.medium()
                    modelContext.delete(movie)
                    try? modelContext.save()
                    dismiss()
                }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Dieser Eintrag wird dauerhaft aus deiner Bibliothek entfernt.")
        }
        .task(id: initialDraft?.libraryKey ?? resolvedMovie?.id.uuidString ?? "detail") {
            await loadFullDetailsIfNeeded()
        }
    }

    // MARK: - Hero Artwork & Core Metadata
    private var heroHeader: some View {
        ZStack(alignment: .bottomLeading) {
            // Backdrop Artwork
            Color.clear
                .frame(height: 250)
                .overlay {
                    if !backdropURL.isEmpty {
                        CachedPosterView(
                            urlString: backdropURL,
                            fallbackTitle: titleText,
                            cornerRadius: 0,
                            mediaType: mediaType,
                            showFallbackTitle: false
                        )
                        .opacity(0.65)
                    } else {
                        LinearGradient(
                            colors: [AppTheme.surfaceElevated, AppTheme.background],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.18),
                            Color.black.opacity(0.62),
                            AppTheme.background
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

            // Poster + Title Block
            HStack(alignment: .bottom, spacing: 14) {
                CachedPosterView(
                    urlString: posterURL,
                    fallbackTitle: titleText,
                    cornerRadius: 10,
                    mediaType: mediaType
                )
                .frame(width: 104, height: 156)
                .shadow(color: .black.opacity(0.55), radius: 14, y: 6)

                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        MediaTypeBadge(mediaType: mediaType, compact: false)

                        if isSeries, !seriesStatusText.isEmpty {
                            seriesStatusPill(seriesStatusText)
                        }
                    }

                    Text(titleText)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if showOriginalTitle {
                        Text(originalTitleText)
                            .font(.caption)
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(1)
                    }

                    // Year & Runtime
                    HStack(spacing: 6) {
                        if !yearText.isEmpty {
                            Text(yearText)
                                .monospacedDigit()
                        }
                        if !yearText.isEmpty && !runtimeText.isEmpty {
                            Text("•")
                                .foregroundStyle(AppTheme.textTertiary)
                        }
                        if !runtimeText.isEmpty {
                            Text(runtimeText)
                                .monospacedDigit()
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)

                    // IMDb Badge + Secondary TMDB % + Trailer Chip
                    HStack(spacing: 8) {
                        if let imdb = imdbRating, imdb > 0 {
                            IMDbBadge(score: imdb, isEstimated: imdbIsEstimated, compact: false)
                        }

                        if let tmdb = tmdbPercent, tmdb > 0 {
                            Text("TMDB \(tmdb)%")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if let key = trailerKey, !key.isEmpty,
                           let url = URL(string: "https://www.youtube.com/watch?v=\(key)") {
                            Button {
                                Haptics.light()
                                openURL(url)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 9, weight: .bold))
                                    Text("Trailer")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(AppTheme.textPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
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
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
        }
    }

    private func seriesStatusPill(_ status: String) -> some View {
        let color: Color = {
            switch status {
            case "Laufend": return AppTheme.green
            case "Abgesetzt": return AppTheme.red
            default: return AppTheme.textSecondary
            }
        }()

        return HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(status)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Unsaved Draft CTA Buttons
    private var unsavedDraftCTASection: some View {
        HStack(spacing: 10) {
            Button {
                saveDraftToLibrary(asWatched: false)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Zur Watchlist")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    Color.white,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .lineLimit(1)
            }
            .buttonStyle(.plain)

            Button {
                saveDraftToLibrary(asWatched: true)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Als gesehen speichern")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(AppTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    AppTheme.surfaceElevated,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Saved Quick Toggles & Watched Date
    private func savedTrackingSection(movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                quickToggleButton(
                    title: "Watchlist",
                    symbol: movie.isWatchlist && !movie.isWatched ? "bookmark.fill" : "bookmark",
                    isActive: movie.isWatchlist && !movie.isWatched,
                    activeColor: Color.white,
                    activeTextColor: Color.black
                ) {
                    Haptics.medium()
                    withAnimation(.snappy(duration: 0.2)) {
                        if movie.isWatchlist && !movie.isWatched {
                            movie.isWatchlist = false
                        } else {
                            movie.isWatchlist = true
                            movie.isWatched = false
                        }
                        try? modelContext.save()
                    }
                }

                quickToggleButton(
                    title: "Gesehen",
                    symbol: movie.isWatched ? "checkmark.circle.fill" : "checkmark.circle",
                    isActive: movie.isWatched,
                    activeColor: AppTheme.accent,
                    activeTextColor: Color.black
                ) {
                    Haptics.medium()
                    withAnimation(.snappy(duration: 0.2)) {
                        movie.isWatched.toggle()
                        if movie.isWatched {
                            if movie.watchedDate == nil {
                                movie.watchedDate = .now
                            }
                            movie.isWatchlist = false
                            if movie.isSeries {
                                let regular = movie.seasons.filter { $0.number > 0 }.map { $0.number }
                                if !regular.isEmpty {
                                    movie.watchedSeasons = Set(regular)
                                }
                            }
                        } else {
                            movie.isWatchlist = true
                        }
                        try? modelContext.save()
                    }
                }

                quickToggleButton(
                    title: "Favorit",
                    symbol: movie.isFavorite ? "heart.fill" : "heart",
                    isActive: movie.isFavorite,
                    activeColor: AppTheme.favorite,
                    activeTextColor: Color.white
                ) {
                    Haptics.light()
                    withAnimation(.snappy(duration: 0.2)) {
                        movie.isFavorite.toggle()
                        try? modelContext.save()
                    }
                }
            }

            if movie.isWatched {
                HStack {
                    Label("Gesehen am", systemImage: "calendar")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)

                    Spacer()

                    DatePicker(
                        "Gesehen am",
                        selection: Binding(
                            get: { movie.watchedDate ?? .now },
                            set: { newDate in
                                movie.watchedDate = newDate
                                try? modelContext.save()
                            }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "de_CH"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
        }
    }

    private func quickToggleButton(
        title: String,
        symbol: String,
        isActive: Bool,
        activeColor: Color,
        activeTextColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(isActive ? activeTextColor : AppTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                isActive ? activeColor : AppTheme.surface,
                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
            )
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .buttonStyle(.plain)
    }

    // MARK: - TV Series Details & Interactive Staffel-Fortschritt
    private var seriesDetailsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Staffel-Fortschritt")
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)

                    if !seriesSummaryText.isEmpty {
                        Text(seriesSummaryText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Spacer()

                if let movie = resolvedMovie, !seasonsList.isEmpty {
                    let completedCount = seasonsList.filter { movie.watchedSeasons.contains($0.number) }.count
                    Button {
                        toggleAllSeasons(for: movie)
                    } label: {
                        Text(completedCount == seasonsList.count ? "Zurücksetzen" : "Alle gesehen")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let movie = resolvedMovie, !seasonsList.isEmpty {
                // Progress Bar
                let progress = movie.seasonProgress
                let completedCount = seasonsList.filter { movie.watchedSeasons.contains($0.number) }.count

                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(AppTheme.surfaceElevated)
                                .frame(height: 6)

                            Capsule(style: .continuous)
                                .fill(AppTheme.accent)
                                .frame(width: max(0, proxy.size.width * progress), height: 6)
                        }
                    }
                    .frame(height: 6)

                    Text("\(completedCount) von \(seasonsList.count) Staffeln gesehen")
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textTertiary)
                }

                // Interactive Season Rows
                VStack(spacing: 8) {
                    ForEach(seasonsList) { season in
                        let isDone = movie.watchedSeasons.contains(season.number)
                        Button {
                            toggleSeason(season.number, for: movie)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(isDone ? AppTheme.accent : AppTheme.textTertiary)

                                Text("Staffel \(season.number)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)

                                if season.episodeCount > 0 {
                                    Text("(\(season.episodeCount) Ep.)")
                                        .font(.caption.weight(.medium))
                                        .monospacedDigit()
                                        .foregroundStyle(AppTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if let year = season.airYear, year > 0 {
                                    Text("\(year)")
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(AppTheme.textTertiary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                isDone ? AppTheme.surfaceElevated : AppTheme.background.opacity(0.45),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if !seasonsList.isEmpty {
                // Read-only Season Preview for unsaved Draft
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasonsList) { season in
                            HStack(spacing: 5) {
                                Text("Staffel \(season.number)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.textPrimary)
                                if season.episodeCount > 0 {
                                    Text("(\(season.episodeCount) Ep.)")
                                        .font(.caption2)
                                        .monospacedDigit()
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private func toggleSeason(_ number: Int, for movie: Movie) {
        Haptics.selection()
        withAnimation(.snappy(duration: 0.2)) {
            var watched = movie.watchedSeasons
            if watched.contains(number) {
                watched.remove(number)
            } else {
                watched.insert(number)
            }
            movie.watchedSeasons = watched

            let regularNumbers = Set(seasonsList.map { $0.number })
            if !regularNumbers.isEmpty && regularNumbers.isSubset(of: watched) {
                movie.isWatched = true
                if movie.watchedDate == nil {
                    movie.watchedDate = .now
                }
                movie.isWatchlist = false
            }
            try? modelContext.save()
        }
    }

    private func toggleAllSeasons(for movie: Movie) {
        Haptics.medium()
        withAnimation(.snappy(duration: 0.2)) {
            let regularNumbers = Set(seasonsList.map { $0.number })
            if regularNumbers.isSubset(of: movie.watchedSeasons) {
                movie.watchedSeasons = []
                movie.isWatched = false
                movie.isWatchlist = true
            } else {
                movie.watchedSeasons = regularNumbers
                movie.isWatched = true
                if movie.watchedDate == nil {
                    movie.watchedDate = .now
                }
                movie.isWatchlist = false
            }
            try? modelContext.save()
        }
    }

    // MARK: - Synopsis, Genres & Credits Card
    private var synopsisAndCreditsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(genres, id: \.self) { genre in
                            Text(genre)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    AppTheme.surfaceElevated,
                                    in: Capsule(style: .continuous)
                                )
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            if !overviewText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Handlung")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)

                    Text(overviewText)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textPrimary.opacity(0.92))
                        .lineSpacing(3)
                        .lineLimit(overviewExpanded ? nil : 4)
                        .onTapGesture {
                            withAnimation(.snappy(duration: 0.2)) {
                                overviewExpanded.toggle()
                            }
                        }

                    if overviewText.count > 210 {
                        Button(overviewExpanded ? "Weniger anzeigen" : "Mehr anzeigen") {
                            withAnimation(.snappy(duration: 0.2)) {
                                overviewExpanded.toggle()
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.accent)
                        .buttonStyle(.plain)
                    }
                }
            }

            if isSeries && !creatorsList.isEmpty {
                creditRow(label: "Idee", value: creatorsList.joined(separator: ", "))
            } else if !directorText.isEmpty {
                creditRow(label: isSeries ? "Produktion / Regie" : "Regie", value: directorText)
            }

            if !castList.isEmpty {
                creditRow(label: "Besetzung", value: castList.prefix(6).joined(separator: ", "))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private func creditRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.textTertiary)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
        }
    }

    // MARK: - Personal Rating & Comment Section
    private func personalReviewSection(movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            RatingControlView(
                rating: Binding(
                    get: { movie.userRating },
                    set: { newVal in
                        movie.userRating = newVal.map { RatingFormatter.snap($0) }
                        movie.ratingScaleVersion = 2
                        try? modelContext.save()
                    }
                )
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Persönliche Notiz")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)

                TextField(
                    "Kurzer Kommentar (wird beim Markdown-Export übernommen)…",
                    text: Binding(
                        get: { movie.userComment },
                        set: { newComment in
                            movie.userComment = newComment
                            try? modelContext.save()
                        }
                    ),
                    axis: .vertical
                )
                .lineLimit(1...4)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
                .padding(12)
                .background(
                    AppTheme.surfaceElevated,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            }
            .padding(16)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )
        }
    }

    // MARK: - Swiss Streaming Section
    private var streamingSection: some View {
        let regionCode = AppSettings.shared.watchRegion
        let grouped = groupedProviders(streamingProviders)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Streaming (\(regionCode))")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)

                Spacer()

                if !streamingProviders.isEmpty {
                    Text("JustWatch / TMDB")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textTertiary)
                }
            }

            if grouped.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "play.tv")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(AppTheme.textTertiary)
                    Text("Aktuell kein Streaming-Abo in \(regionCode) gelistet.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(grouped, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(group.providers) { provider in
                                        HStack(spacing: 8) {
                                            ProviderIconBadge(provider: provider, size: 24)
                                            Text(provider.name)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(AppTheme.textPrimary)
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 8)
                                        .background(
                                            AppTheme.surfaceElevated,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        )
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(14)
                .background(
                    AppTheme.surface,
                    in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                )
            }
        }
    }

    private struct ProviderBucket {
        let title: String
        let providers: [StreamingProvider]
    }

    private func groupedProviders(_ list: [StreamingProvider]) -> [ProviderBucket] {
        guard !list.isEmpty else { return [] }

        func deduplicate(_ items: [StreamingProvider]) -> [StreamingProvider] {
            var seen = Set<String>()
            return items.filter { seen.insert($0.name.lowercased()).inserted }
        }

        let streamItems = deduplicate(list.filter { $0.isStreaming })
        let rentItems = deduplicate(list.filter { $0.availabilityType == .rent })
        let buyItems = deduplicate(list.filter { $0.availabilityType == .buy })
        let cinemaItems = deduplicate(list.filter { $0.availabilityType == .cinema })

        var buckets: [ProviderBucket] = []
        if !streamItems.isEmpty {
            buckets.append(ProviderBucket(title: "Im Abo / Stream", providers: streamItems))
        }
        if !rentItems.isEmpty {
            buckets.append(ProviderBucket(title: "Leihen", providers: rentItems))
        }
        if !buyItems.isEmpty {
            buckets.append(ProviderBucket(title: "Kaufen", providers: buyItems))
        }
        if !cinemaItems.isEmpty {
            buckets.append(ProviderBucket(title: "Kino", providers: cinemaItems))
        }
        return buckets
    }

    // MARK: - Magnet Links Section Binding
    @ViewBuilder
    private var magnetLinksSection: some View {
        if let movie = resolvedMovie {
            MagnetLinkSectionView(
                magnetLinks: Binding(
                    get: { movie.magnetLinks },
                    set: { updated in
                        movie.magnetLinks = updated
                        try? modelContext.save()
                    }
                ),
                mediaType: movie.mediaType,
                seasons: seasonsList,
                isRefreshing: isRefreshingMagnets,
                onReload: { seasonNum in
                    await reloadMagnetsForSavedMovie(movie, seasonNumber: seasonNum)
                },
                onAddManual: { newLink in
                    var current = movie.magnetLinks
                    current.insert(newLink, at: 0)
                    movie.magnetLinks = current
                    try? modelContext.save()
                },
                onDelete: { target in
                    var current = movie.magnetLinks
                    current.removeAll { $0.id == target.id }
                    movie.magnetLinks = current
                    try? modelContext.save()
                }
            )
        } else {
            MagnetLinkSectionView(
                magnetLinks: Binding(
                    get: { draftState?.magnetLinks ?? initialDraft?.magnetLinks ?? [] },
                    set: { updated in
                        if var draft = draftState ?? initialDraft {
                            draft.magnetLinks = updated
                            draftState = draft
                        }
                    }
                ),
                mediaType: mediaType,
                seasons: seasonsList,
                isRefreshing: isRefreshingMagnets,
                onReload: { seasonNum in
                    await reloadMagnetsForDraft(seasonNumber: seasonNum)
                }
            )
        }
    }

    // MARK: - Actions & Background Fetching
    private func saveDraftToLibrary(asWatched: Bool) {
        guard let draft = activeDraft else { return }
        Haptics.success()

        let movie = draft.toMovie(
            isWatchlist: !asWatched,
            isWatched: asWatched,
            watchedDate: asWatched ? .now : nil
        )
        if asWatched && movie.isSeries {
            let regular = movie.seasons.filter { $0.number > 0 }.map { $0.number }
            if !regular.isEmpty {
                movie.watchedSeasons = Set(regular)
            }
        }
        modelContext.insert(movie)
        try? modelContext.save()

        Task {
            await LibraryIndexer.shared.refreshMetadata(for: movie, includeMagnets: true, in: modelContext)
        }
    }

    private func refreshSavedMovie(_ movie: Movie) {
        Haptics.light()
        isRefreshingMetadata = true
        Task {
            await LibraryIndexer.shared.refreshMetadata(for: movie, includeMagnets: true, in: modelContext)
            isRefreshingMetadata = false
        }
    }

    private func reloadMagnetsForSavedMovie(_ movie: Movie, seasonNumber: Int?) async {
        isRefreshingMagnets = true
        defer { isRefreshingMagnets = false }
        _ = try? await LibraryIndexer.shared.refreshMagnets(
            for: movie,
            seasonNumber: seasonNumber,
            in: modelContext
        )
    }

    private func reloadMagnetsForDraft(seasonNumber: Int?) async {
        guard let draft = activeDraft else { return }
        let config = AppSettings.shared.magnetConfiguration
        guard config.isEnabled else { return }

        isRefreshingMagnets = true
        defer { isRefreshingMagnets = false }

        let query = MagnetSearchQuery(
            mediaType: draft.mediaType,
            title: draft.title,
            originalTitle: draft.originalTitle,
            releaseYear: draft.releaseYear,
            imdbID: draft.imdbID,
            tmdbID: draft.id,
            seasonNumber: seasonNumber
        )

        if let fetched = try? await ConfigurableMagnetService().searchMagnets(for: query, config: config),
           !fetched.isEmpty {
            var updated = draft
            var existingHashes = Set(updated.magnetLinks.compactMap { $0.infoHash })
            for item in fetched {
                if let hash = item.infoHash {
                    if existingHashes.insert(hash).inserted {
                        updated.magnetLinks.append(item)
                    }
                } else if !updated.magnetLinks.contains(where: { $0.id == item.id }) {
                    updated.magnetLinks.append(item)
                }
            }
            draftState = updated
        }
    }

    private func loadFullDetailsIfNeeded() async {
        // If not yet saved in SwiftData, fetch full TMDB details & magnets for the preview draft
        guard resolvedMovie == nil, let draft = activeDraft, draft.id > 0 else {
            return
        }

        let needsFullMetadata = draft.runtimeMinutes == 0
            || (draft.mediaType == .tv && draft.seasons.isEmpty)
            || draft.cast.isEmpty

        guard needsFullMetadata else { return }

        isLoadingDraftDetails = true
        defer { isLoadingDraftDetails = false }

        let settings = AppSettings.shared
        do {
            var fullDraft = try await TMDBService().fetchCompleteMedia(
                tmdbID: draft.id,
                mediaType: draft.mediaType,
                apiKey: settings.cleanTMDBKey,
                omdbKey: settings.cleanOMDbKey,
                region: settings.watchRegion,
                language: settings.languageCode
            )

            let magConfig = settings.magnetConfiguration
            if magConfig.isEnabled && fullDraft.magnetLinks.isEmpty {
                let query = MagnetSearchQuery(
                    mediaType: fullDraft.mediaType,
                    title: fullDraft.title,
                    originalTitle: fullDraft.originalTitle,
                    releaseYear: fullDraft.releaseYear,
                    imdbID: fullDraft.imdbID,
                    tmdbID: fullDraft.id
                )
                if let magnets = try? await ConfigurableMagnetService().searchMagnets(for: query, config: magConfig),
                   !magnets.isEmpty {
                    fullDraft.magnetLinks = magnets
                }
            } else if fullDraft.magnetLinks.isEmpty && !draft.magnetLinks.isEmpty {
                fullDraft.magnetLinks = draft.magnetLinks
            }

            if !Task.isCancelled {
                draftState = fullDraft
            }
        } catch {
            // Keep initial draft preview gracefully if offline or no TMDB API key
        }
    }
}
