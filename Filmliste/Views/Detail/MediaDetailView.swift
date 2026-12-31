import SwiftUI
import SwiftData

struct MediaDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let explicitMovie: Movie?
    private let initialDraft: IndexedMediaDraft?

    @State private var matchedSavedMovie: Movie?
    @State private var draftState: IndexedMediaDraft?
    @State private var ambientColor: Color?
    @State private var isLoadingDraftDetails = false
    @State private var isRefreshingMagnets = false
    @State private var isRefreshingMetadata = false
    @State private var isShowingDeleteConfirmation = false
    @State private var overviewExpanded = false
    @State private var trackingFeedbackTick = 0
    @State private var selectedSeason: Int = 1
    @State private var selectedEpisode: Int = 1
    @State private var didInitSeriesSelection = false
    @State private var userDidChangeEpisode = false

    // Debounced personal note state (prevents SwiftData save on every keystroke)
    @State private var noteDraft: String = ""
    @State private var loadedNoteMovieID: UUID?
    @State private var noteSaveTask: Task<Void, Never>?
    @FocusState private var isNoteFocused: Bool

    init(movie: Movie) {
        self.explicitMovie = movie
        self.initialDraft = nil
        self._matchedSavedMovie = State(initialValue: nil)
        self._draftState = State(initialValue: nil)
        self._noteDraft = State(initialValue: movie.userComment)
        self._loadedNoteMovieID = State(initialValue: movie.id)
    }

    init(draft: IndexedMediaDraft) {
        self.explicitMovie = nil
        self.initialDraft = draft
        self._matchedSavedMovie = State(initialValue: nil)
        self._draftState = State(initialValue: draft)
    }

    private var resolvedMovie: Movie? {
        if let explicitMovie {
            return (explicitMovie.modelContext != nil && !explicitMovie.isDeleted) ? explicitMovie : nil
        }
        if let matchedSavedMovie, matchedSavedMovie.modelContext != nil, !matchedSavedMovie.isDeleted {
            return matchedSavedMovie
        }
        return nil
    }

    private var activeDraft: IndexedMediaDraft? {
        draftState ?? initialDraft
    }

    // MARK: - Unified Display Accessors
    private var mediaType: MediaType {
        resolvedMovie?.mediaType ?? activeDraft?.mediaType ?? .movie
    }

    private var isSeries: Bool { mediaType == .tv }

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
        return (draft.seriesStatus == "Laufend" || draft.seriesStatus == "Returning Series")
            ? "\(draft.releaseYear)–"
            : "\(draft.releaseYear)"
    }

    private var runtimeText: String {
        if let movie = resolvedMovie {
            return movie.formattedRuntime
        }
        guard let mins = activeDraft?.runtimeMinutes, mins > 0 else { return "" }
        return isSeries ? L10n.episodeRuntime(minutes: mins) : L10n.runtime(minutes: mins)
    }

    /// Strictly genuine verified IMDb score only (never a disguised TMDB score).
    private var verifiedIMDbScore: Double? {
        if let movie = resolvedMovie {
            return movie.verifiedIMDbRating
        }
        if let draft = activeDraft, !draft.imdbIsEstimated, let score = draft.imdbRating, score > 0 {
            return score
        }
        return nil
    }

    private var honestTMDBScore: Double? {
        if let movie = resolvedMovie {
            return movie.displayTMDBRating
        }
        if let tmdb = activeDraft?.tmdbRating, tmdb > 0 {
            return (tmdb * 10.0).rounded() / 10.0
        }
        if let pct = activeDraft?.tmdbRatingPercent, pct > 0 {
            return Double(pct) / 10.0
        }
        return nil
    }

    private var tmdbPercent: Int? {
        if let pct = resolvedMovie?.tmdbRatingPercent ?? activeDraft?.tmdbRatingPercent, pct > 0 {
            return pct
        }
        return honestTMDBScore.map { Int(($0 * 10.0).rounded()) }
    }

    private var genres: [String] {
        if let movie = resolvedMovie {
            return movie.genres
        }
        return GenreCatalog.disambiguateCompositeGenres(
            activeDraft?.genres ?? [],
            title: titleText,
            originalTitle: originalTitleText,
            overview: overviewText
        )
    }

    private var overviewText: String {
        let raw = (resolvedMovie?.overview ?? activeDraft?.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? L10n.noDescription : raw
    }

    private var hasRealOverview: Bool {
        let raw = (resolvedMovie?.overview ?? activeDraft?.overview ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !raw.isEmpty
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
            parts.append(L10n.seasons(draft.numberOfSeasons))
        }
        if draft.numberOfEpisodes > 0 {
            parts.append(L10n.episodes(draft.numberOfEpisodes))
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
                fullBleedHeroHeader

                VStack(alignment: .leading, spacing: 20) {
                    if let movie = resolvedMovie {
                        savedTrackingSection(movie: movie)
                    } else {
                        unsavedDraftCTASection
                    }

                    if isSeries {
                        seriesDetailsSection
                    }

                    if !genres.isEmpty || hasRealOverview || !directorText.isEmpty || !creatorsList.isEmpty || !castList.isEmpty {
                        synopsisAndCreditsCard
                    }

                    if let movie = resolvedMovie {
                        personalReviewSection(movie: movie)
                    }

                    streamingSection

                    magnetLinksSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(AppTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if isIndexingNow {
                ToolbarItem(placement: .topBarTrailing) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                }
            }

            if let movie = resolvedMovie {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            refreshSavedMovie(movie)
                        } label: {
                            Label(L10n.refreshAllDetails, systemImage: "arrow.clockwise")
                        }

                        if let key = trailerKey, !key.isEmpty,
                           let youtubeURL = URL(string: "https://www.youtube.com/watch?v=\(key)") {
                            Button {
                                openURL(youtubeURL)
                            } label: {
                                Label(L10n.openTrailer, systemImage: "play.rectangle")
                            }
                        }

                        if let imdbID = movie.imdbID, !imdbID.isEmpty,
                           let imdbURL = URL(string: "https://www.imdb.com/title/\(imdbID)/") {
                            Button {
                                openURL(imdbURL)
                            } label: {
                                Label(L10n.openOnIMDb, systemImage: "safari")
                            }
                        }

                        Divider()

                        Button(role: .destructive) {
                            isShowingDeleteConfirmation = true
                        } label: {
                            Label(L10n.deleteFromLibrary, systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                }
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: trackingFeedbackTick)
        .confirmationDialog(
            L10n.deleteEntryTitle,
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            if let movie = resolvedMovie {
                Button(L10n.deleteEntryAction(movie.title), role: .destructive) {
                    Haptics.medium()
                    noteSaveTask?.cancel()
                    matchedSavedMovie = nil
                    modelContext.delete(movie)
                    try? modelContext.save()
                    dismiss()
                }
            }
            Button(L10n.cancel, role: .cancel) {}
        } message: {
            Text(L10n.deleteEntryMessage)
        }
        .onAppear {
            lookupSavedMovieForDraftIfNeeded()
            syncNoteDraftFromMovieIfNeeded()
        }
        .onChange(of: resolvedMovie?.id) { _, _ in
            syncNoteDraftFromMovieIfNeeded()
        }
        .onChange(of: isNoteFocused) { _, focused in
            if !focused {
                noteSaveTask?.cancel()
                commitNoteIfNeeded()
            }
        }
        .onChange(of: seasonsList) { _, _ in
            if !userDidChangeEpisode {
                initializeSeriesSelection(allowHydrationUpdate: true)
            }
        }
        .onDisappear {
            noteSaveTask?.cancel()
            commitNoteIfNeeded()
        }
        .task(id: posterURL) {
            let source = posterURL.isEmpty ? backdropURL : posterURL
            guard !source.isEmpty else { return }
            if let cached = PosterPaletteService.shared.cachedColor(for: source) {
                ambientColor = cached
                return
            }
            if let extracted = await PosterPaletteService.shared.ambientColor(for: source), !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.55)) {
                    ambientColor = extracted
                }
            }
        }
        .task(id: initialDraft?.libraryKey ?? explicitMovie?.id.uuidString ?? "detail") {
            lookupSavedMovieForDraftIfNeeded()
            syncNoteDraftFromMovieIfNeeded()
            initializeSeriesSelection(allowHydrationUpdate: false)
            await loadFullDetailsIfNeeded()
            if !userDidChangeEpisode {
                initializeSeriesSelection(allowHydrationUpdate: true)
            }
            await autoLoadTorrentsIfNeeded()
        }
    }

    // MARK: - Full-Bleed Stretchy Hero with Poster-Adaptive Ambient Atmosphere (Zero GeometryReader!)
    private var fullBleedHeroHeader: some View {
        let baseHeight: CGFloat = 340
        let washColor = ambientColor ?? AppTheme.surfaceElevated

        return ZStack(alignment: .bottomLeading) {
            ZStack {
                // Ambient poster-extracted color wash seamlessly fading to pure #000000
                LinearGradient(
                    colors: [
                        washColor.opacity(0.88),
                        washColor.opacity(0.45),
                        AppTheme.background
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                if !backdropURL.isEmpty {
                    CachedPosterView(
                        urlString: backdropURL,
                        fallbackTitle: titleText,
                        cornerRadius: 0,
                        mediaType: mediaType,
                        showFallbackTitle: false
                    )
                    .opacity(0.72)
                }

                // Soft top scrim for transparent Liquid Glass back button legibility
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.55),
                            Color.black.opacity(0.22),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 112)
                    Spacer(minLength: 0)
                }

                // Seamless multi-stop bottom fade into OLED #000000 with subtle ambient tint
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: washColor.opacity(0.22), location: 0.42),
                        .init(color: Color.black.opacity(0.72), location: 0.76),
                        .init(color: AppTheme.background, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(maxWidth: .infinity)
            .frame(height: baseHeight)
            .clipped()
            .visualEffect { content, proxy in
                let minY = proxy.frame(in: .scrollView(axis: .vertical)).minY
                let stretch = max(0, minY)
                let scale = 1.0 + (stretch / baseHeight)
                return content.scaleEffect(x: scale, y: scale, anchor: .bottom)
            }

            // Poster + Title Block
            HStack(alignment: .bottom, spacing: 14) {
                CachedPosterView(
                    urlString: posterURL,
                    fallbackTitle: titleText,
                    cornerRadius: 11,
                    mediaType: mediaType
                )
                .frame(width: 106, height: 159)
                .shadow(color: .black.opacity(0.60), radius: 16, y: 6)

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
                    .lineLimit(1)

                    // Honest Ratings Row + Trailer Pill
                    HStack(spacing: 7) {
                        if let imdb = verifiedIMDbScore {
                            IMDbBadge(score: imdb, compact: false)

                            if let tmdbPct = tmdbPercent, tmdbPct > 0 {
                                Text("TMDB \(tmdbPct)%")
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
                        } else if let tmdb = honestTMDBScore {
                            TMDBRatingBadge(score: tmdb, compact: false, showLabel: true)
                        }

                        if let key = trailerKey, !key.isEmpty,
                           let url = URL(string: "https://www.youtube.com/watch?v=\(key)") {
                            Button {
                                Haptics.light()
                                openURL(url)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 9, weight: .bold))
                                    Text("Trailer")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(AppTheme.textPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .floatingGlassCapsule(isSelected: false, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }

    private func seriesStatusPill(_ status: String) -> some View {
        let localized = L10n.seriesStatus(status)
        let color: Color = {
            switch status {
            case "Laufend", "Returning Series": return AppTheme.seederGreen
            case "Abgesetzt", "Canceled": return AppTheme.red
            default: return AppTheme.textSecondary
            }
        }()

        return HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(localized)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(AppTheme.textPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(AppTheme.surfaceElevated.opacity(0.88), in: Capsule(style: .continuous))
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
                    Text(L10n.addToWatchlist)
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    AppTheme.accent,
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
                    Text(L10n.markWatched)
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

    // MARK: - Saved Quick Toggles & Optional Editable Watched Date
    private func savedTrackingSection(movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                quickToggleButton(
                    title: L10n.watchlist,
                    symbol: movie.isWatchlist && !movie.isWatched ? "bookmark.fill" : "bookmark",
                    isActive: movie.isWatchlist && !movie.isWatched,
                    activeColor: Color.white,
                    activeTextColor: Color.black
                ) {
                    trackingFeedbackTick += 1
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
                    title: L10n.watched,
                    symbol: movie.isWatched ? "checkmark.circle.fill" : "checkmark.circle",
                    isActive: movie.isWatched,
                    activeColor: AppTheme.accent,
                    activeTextColor: Color.black
                ) {
                    trackingFeedbackTick += 1
                    withAnimation(.snappy(duration: 0.2)) {
                        movie.isWatched.toggle()
                        if movie.isWatched {
                            movie.isWatchlist = false
                            if movie.watchedDate == nil {
                                movie.watchedDate = .now
                            }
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
                    title: L10n.favorite,
                    symbol: movie.isFavorite ? "heart.fill" : "heart",
                    isActive: movie.isFavorite,
                    activeColor: AppTheme.favorite,
                    activeTextColor: Color.white
                ) {
                    trackingFeedbackTick += 1
                    withAnimation(.snappy(duration: 0.2)) {
                        movie.isFavorite.toggle()
                        try? modelContext.save()
                    }
                }
            }

            if movie.isWatched {
                HStack(spacing: 10) {
                    Label(L10n.watchedOn, systemImage: "calendar")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    if let existingDate = movie.watchedDate {
                        DatePicker(
                            L10n.watchedOn,
                            selection: Binding(
                                get: { existingDate },
                                set: { newDate in
                                    movie.watchedDate = newDate
                                    try? modelContext.save()
                                }
                            ),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .tint(AppTheme.accent)

                        Button {
                            Haptics.light()
                            withAnimation(.snappy(duration: 0.18)) {
                                movie.watchedDate = nil
                                try? modelContext.save()
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(AppTheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.noDate)
                    } else {
                        Text(L10n.noDate)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.textTertiary)
                            .lineLimit(1)

                        Button {
                            Haptics.light()
                            withAnimation(.snappy(duration: 0.18)) {
                                movie.watchedDate = .now
                                try? modelContext.save()
                            }
                        } label: {
                            Text(L10n.setDate)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppTheme.accent, in: Capsule(style: .continuous))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.plain)
                    }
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

    // MARK: - TV Series Details & Interactive Season Tracker
    private var seriesDetailsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.seasonProgress)
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)

                    if !seriesSummaryText.isEmpty {
                        Text(seriesSummaryText)
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Spacer()

                if let movie = resolvedMovie, !seasonsList.isEmpty {
                    let completedCount = seasonsList.filter { movie.watchedSeasons.contains($0.number) }.count
                    Button {
                        toggleAllSeasons(for: movie)
                    } label: {
                        Text(completedCount == seasonsList.count ? L10n.reset : L10n.allWatched)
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
                let progress = movie.seasonProgress
                let completedCount = seasonsList.filter { movie.watchedSeasons.contains($0.number) }.count

                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: min(1.0, max(0.0, progress)), total: 1.0)
                        .tint(AppTheme.accent)

                    Text(L10n.seasonsCompleted(completedCount, of: seasonsList.count))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textTertiary)
                }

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

                                Text(L10n.seasonLabel(season.number))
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
                                    Text(String(year))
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
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasonsList) { season in
                            HStack(spacing: 5) {
                                Text(L10n.seasonLabel(season.number))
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
                movie.isWatchlist = false
                if movie.watchedDate == nil {
                    movie.watchedDate = .now
                }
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
                movie.isWatchlist = false
                if movie.watchedDate == nil {
                    movie.watchedDate = .now
                }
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
                            Text(L10n.genre(genre))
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

            if hasRealOverview {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.synopsis)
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
                        Button(overviewExpanded ? L10n.showLess : L10n.showMore) {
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
                creditRow(label: L10n.createdBy, value: creatorsList.joined(separator: ", "))
            } else if !directorText.isEmpty {
                creditRow(label: isSeries ? L10n.crewFallback : L10n.director, value: directorText)
            }

            if !castList.isEmpty {
                creditRow(label: L10n.cast, value: castList.prefix(6).joined(separator: ", "))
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

    // MARK: - 10-Star Rating & Debounced Multi-Line Personal Note
    private func personalReviewSection(movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            StarRatingView(committedRating: movie.userRating) { newVal in
                movie.userRating = newVal.map { RatingFormatter.snap($0) }
                movie.ratingScaleVersion = 2
                try? modelContext.save()
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.personalNote)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textSecondary)

                TextField(
                    L10n.notePlaceholder,
                    text: $noteDraft,
                    axis: .vertical
                )
                .focused($isNoteFocused)
                .lineLimit(1...4)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textPrimary)
                .padding(12)
                .background(
                    AppTheme.surfaceElevated,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .onChange(of: noteDraft) { _, _ in
                    scheduleDebouncedNoteSave()
                }
            }
            .padding(16)
            .background(
                AppTheme.surface,
                in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
            )
        }
    }

    private func syncNoteDraftFromMovieIfNeeded() {
        guard let movie = resolvedMovie else { return }
        if loadedNoteMovieID != movie.id {
            loadedNoteMovieID = movie.id
            noteDraft = movie.userComment
        } else if !isNoteFocused && noteDraft != movie.userComment {
            noteDraft = movie.userComment
        }
    }

    private func scheduleDebouncedNoteSave() {
        noteSaveTask?.cancel()
        noteSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            commitNoteIfNeeded()
        }
    }

    private func commitNoteIfNeeded() {
        guard let movie = resolvedMovie,
              movie.modelContext != nil,
              !movie.isDeleted,
              movie.userComment != noteDraft else {
            return
        }
        movie.userComment = noteDraft
        try? modelContext.save()
    }

    // MARK: - Streaming Section (Inner Horizontal Margins Fix Clipping!)
    private var streamingSection: some View {
        let regionCode = AppSettings.shared.watchRegion
        let grouped = groupedProviders(streamingProviders)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.streamingTitle(region: regionCode))
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                if !streamingProviders.isEmpty {
                    Text("JustWatch / TMDB")
                        .font(.caption2)
                        .foregroundStyle(AppTheme.textTertiary)
                        .lineLimit(1)
                }
            }

            if grouped.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "play.tv")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(AppTheme.textTertiary)
                    Text(L10n.noStreaming(region: regionCode))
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
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(grouped, id: \.title) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)
                                .padding(.horizontal, 14)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(group.providers) { provider in
                                        HStack(spacing: 8) {
                                            ProviderIconBadge(
                                                provider: provider,
                                                size: 22,
                                                cornerRadius: 5
                                            )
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
                            .contentMargins(.horizontal, 14, for: .scrollContent)
                        }
                    }
                }
                .padding(.vertical, 14)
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
            buckets.append(ProviderBucket(title: L10n.bucketStream, providers: streamItems))
        }
        if !rentItems.isEmpty {
            buckets.append(ProviderBucket(title: L10n.bucketRent, providers: rentItems))
        }
        if !buyItems.isEmpty {
            buckets.append(ProviderBucket(title: L10n.bucketBuy, providers: buyItems))
        }
        if !cinemaItems.isEmpty {
            buckets.append(ProviderBucket(title: L10n.bucketCinema, providers: cinemaItems))
        }
        return buckets
    }

    // MARK: - Magnet & Torrent Links Section Binding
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
                selectedSeason: $selectedSeason,
                selectedEpisode: $selectedEpisode,
                isRefreshing: isRefreshingMagnets,
                onReload: { seasonNum, epNum in
                    await reloadMagnetsForSavedMovie(
                        movie,
                        seasonNumber: seasonNum,
                        episodeNumber: epNum,
                        forceRefresh: true
                    )
                },
                onSelectEpisode: { seasonNum, epNum in
                    userDidChangeEpisode = true
                    await reloadMagnetsForSavedMovie(
                        movie,
                        seasonNumber: seasonNum,
                        episodeNumber: epNum,
                        forceRefresh: false
                    )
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
                selectedSeason: $selectedSeason,
                selectedEpisode: $selectedEpisode,
                isRefreshing: isRefreshingMagnets,
                onReload: { seasonNum, epNum in
                    await reloadMagnetsForDraft(
                        seasonNumber: seasonNum,
                        episodeNumber: epNum,
                        forceRefresh: true
                    )
                },
                onSelectEpisode: { seasonNum, epNum in
                    userDidChangeEpisode = true
                    await reloadMagnetsForDraft(
                        seasonNumber: seasonNum,
                        episodeNumber: epNum,
                        forceRefresh: false
                    )
                }
            )
        }
    }

    // MARK: - Actions & Background Fetching
    private func lookupSavedMovieForDraftIfNeeded() {
        guard explicitMovie == nil,
              let draft = draftState ?? initialDraft,
              draft.id > 0 else {
            return
        }
        if let current = matchedSavedMovie,
           current.modelContext != nil,
           !current.isDeleted,
           current.tmdbID == draft.id,
           current.mediaType == draft.mediaType {
            return
        }

        let targetID: Int? = draft.id
        let targetTypeRaw = draft.mediaType.rawValue
        var descriptor = FetchDescriptor<Movie>(
            predicate: #Predicate<Movie> { item in
                item.tmdbID == targetID && item.mediaTypeRaw == targetTypeRaw
            }
        )
        descriptor.fetchLimit = 1
        matchedSavedMovie = (try? modelContext.fetch(descriptor))?.first
    }

    private func initializeSeriesSelection(allowHydrationUpdate: Bool) {
        guard isSeries else { return }
        if didInitSeriesSelection && (!allowHydrationUpdate || userDidChangeEpisode) {
            return
        }
        didInitSeriesSelection = true

        let resolvedSeason: Int
        if let movie = resolvedMovie {
            resolvedSeason = LibraryIndexer.shared.nextSeasonToWatch(for: movie)
        } else if let firstSeason = seasonsList.first?.number {
            resolvedSeason = max(1, firstSeason)
        } else {
            resolvedSeason = 1
        }

        if selectedSeason != resolvedSeason {
            selectedSeason = resolvedSeason
            selectedEpisode = 1
        } else if !allowHydrationUpdate {
            selectedEpisode = 1
        }
    }

    private func autoLoadTorrentsIfNeeded() async {
        let dualConfig = AppSettings.shared.dualTorrentConfiguration
        guard dualConfig.hasAnyEnabled else { return }

        if let movie = resolvedMovie {
            let targetSeason: Int? = movie.isSeries ? max(1, selectedSeason) : nil
            let targetEpisode: Int? = movie.isSeries ? max(1, selectedEpisode) : nil
            let cacheKey = TorrentCacheService.cacheKey(
                mediaType: movie.mediaType,
                imdbID: movie.imdbID,
                tmdbID: movie.tmdbID,
                season: targetSeason,
                episode: targetEpisode
            )

            // Skip auto-fetch if already cached in memory (including cached empty [] result) or saved in SwiftData
            if TorrentCacheService.shared.cachedItems(for: cacheKey, config: dualConfig) != nil {
                return
            }

            if movie.isSeries, let s = targetSeason, let e = targetEpisode {
                let epTag = String(format: "S%02dE%02d", s, e)
                let alreadyHasEpisode = movie.magnetLinks.contains { $0.episodeTag == epTag }
                if alreadyHasEpisode { return }
            } else if movie.magnetLinks.contains(where: { $0.addedManually != true }) {
                return
            }

            await reloadMagnetsForSavedMovie(
                movie,
                seasonNumber: targetSeason,
                episodeNumber: targetEpisode,
                forceRefresh: false
            )
        } else if let draft = activeDraft {
            let targetSeason: Int? = draft.mediaType == .tv ? max(1, selectedSeason) : nil
            let targetEpisode: Int? = draft.mediaType == .tv ? max(1, selectedEpisode) : nil
            let cacheKey = TorrentCacheService.cacheKey(
                mediaType: draft.mediaType,
                imdbID: draft.imdbID,
                tmdbID: draft.id,
                season: targetSeason,
                episode: targetEpisode
            )
            if TorrentCacheService.shared.cachedItems(for: cacheKey, config: dualConfig) != nil {
                return
            }

            let hasAny = draft.magnetLinks.contains { item in
                if draft.mediaType == .tv, let s = targetSeason, let e = targetEpisode {
                    return item.episodeTag == String(format: "S%02dE%02d", s, e)
                }
                return true
            }
            if !hasAny {
                await reloadMagnetsForDraft(
                    seasonNumber: targetSeason,
                    episodeNumber: targetEpisode,
                    forceRefresh: false
                )
            }
        }
    }

    private func saveDraftToLibrary(asWatched: Bool) {
        lookupSavedMovieForDraftIfNeeded()
        if let existing = resolvedMovie {
            if asWatched {
                existing.isWatched = true
                existing.isWatchlist = false
                if existing.watchedDate == nil {
                    existing.watchedDate = .now
                }
            } else if !existing.isWatched {
                existing.isWatchlist = true
            }
            try? modelContext.save()
            syncNoteDraftFromMovieIfNeeded()
            return
        }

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
        matchedSavedMovie = movie
        loadedNoteMovieID = movie.id
        noteDraft = movie.userComment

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

    private func reloadMagnetsForSavedMovie(
        _ movie: Movie,
        seasonNumber: Int?,
        episodeNumber: Int?,
        forceRefresh: Bool
    ) async {
        isRefreshingMagnets = true
        defer { isRefreshingMagnets = false }
        _ = try? await LibraryIndexer.shared.refreshMagnets(
            for: movie,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            forceRefresh: forceRefresh,
            in: modelContext
        )
    }

    private func reloadMagnetsForDraft(
        seasonNumber: Int?,
        episodeNumber: Int?,
        forceRefresh: Bool
    ) async {
        guard var draft = activeDraft else { return }
        let settings = AppSettings.shared
        let dualConfig = settings.dualTorrentConfiguration
        guard dualConfig.hasAnyEnabled else { return }

        isRefreshingMagnets = true
        defer { isRefreshingMagnets = false }

        // Ensure IMDb ID exists before querying Stremio addons
        if (draft.imdbID == nil || draft.imdbID?.isEmpty == true), draft.id > 0 {
            if let resolvedIMDb = await TMDBService().fetchExternalIMDbID(
                tmdbID: draft.id,
                mediaType: draft.mediaType,
                apiKey: settings.cleanTMDBKey
            ) {
                draft.imdbID = resolvedIMDb
                draftState = draft
            }
        }

        let targetSeason: Int? = draft.mediaType == .tv ? max(1, seasonNumber ?? selectedSeason) : nil
        let targetEpisode: Int? = draft.mediaType == .tv ? max(1, episodeNumber ?? selectedEpisode) : nil

        let cacheKey = TorrentCacheService.cacheKey(
            mediaType: draft.mediaType,
            imdbID: draft.imdbID,
            tmdbID: draft.id,
            season: targetSeason,
            episode: targetEpisode
        )

        if !forceRefresh, let cached = TorrentCacheService.shared.cachedItems(for: cacheKey, config: dualConfig) {
            var updated = draft
            updated.magnetLinks = ConfigurableMagnetService.mergeAndDeduplicate(cached + updated.magnetLinks)
            draftState = updated
            return
        }

        let query = MagnetSearchQuery(
            mediaType: draft.mediaType,
            title: draft.title,
            originalTitle: draft.originalTitle,
            releaseYear: draft.releaseYear,
            imdbID: draft.imdbID,
            tmdbID: draft.id,
            seasonNumber: targetSeason,
            episodeNumber: targetEpisode
        )

        if let fetched = try? await ConfigurableMagnetService().searchDualSources(for: query, config: dualConfig) {
            TorrentCacheService.shared.store(fetched, for: cacheKey, config: dualConfig)
            if !fetched.isEmpty || forceRefresh {
                var updated = draft
                let base: [MagnetLinkItem]
                if forceRefresh {
                    let epTag = (draft.mediaType == .tv && targetSeason != nil && targetEpisode != nil)
                        ? String(format: "S%02dE%02d", targetSeason!, targetEpisode!)
                        : nil
                    base = updated.magnetLinks.filter { item in
                        item.addedManually == true || (epTag != nil && item.episodeTag != epTag)
                    }
                } else {
                    base = updated.magnetLinks
                }
                updated.magnetLinks = ConfigurableMagnetService.mergeAndDeduplicate(fetched + base)
                draftState = updated
            }
        }
    }

    private func loadFullDetailsIfNeeded() async {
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

            if fullDraft.magnetLinks.isEmpty && !draft.magnetLinks.isEmpty {
                fullDraft.magnetLinks = draft.magnetLinks
            }

            if !Task.isCancelled {
                draftState = fullDraft
                if !userDidChangeEpisode {
                    initializeSeriesSelection(allowHydrationUpdate: true)
                }
            }
        } catch {
            // Keep initial draft preview gracefully if offline or no TMDB key
        }
    }
}
