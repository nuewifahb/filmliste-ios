import SwiftUI
import SwiftData

struct WatchedView: View {
    @Query(sort: \Movie.addedAt, order: .reverse) private var allItems: [Movie]

    @AppStorage(AppSettings.StorageKeys.watchedSort)
    private var sortRaw: String = WatchedSort.date.rawValue

    @Namespace private var zoomNamespace

    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var searchQuery: String = ""

    private var currentSort: WatchedSort {
        WatchedSort(rawValue: sortRaw) ?? .date
    }

    private var stats: LibraryStatsSnapshot {
        LibraryStatsService.compute(from: allItems)
    }

    private var watchedItems: [Movie] {
        allItems.filter { $0.isWatched }
    }

    private var filteredItems: [Movie] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return watchedItems.filter { item in
            guard mediaTypeFilter.matches(item.mediaType) else { return false }
            if !trimmed.isEmpty {
                let matches = item.title.localizedCaseInsensitiveContains(trimmed)
                    || item.originalTitle.localizedCaseInsensitiveContains(trimmed)
                    || item.userComment.localizedCaseInsensitiveContains(trimmed)
                guard matches else { return false }
            }
            return true
        }
    }

    private struct DiarySection: Identifiable {
        let id: String
        let title: String
        let sortDate: Date?
        let items: [Movie]
    }

    private var dateSections: [DiarySection] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = AppSettings.shared.appLanguage.locale
        formatter.dateFormat = "MMMM yyyy"

        var datedBuckets: [String: (title: String, sortDate: Date, items: [Movie])] = [:]
        var undatedItems: [Movie] = []

        for item in filteredItems {
            guard let wDate = item.watchedDate else {
                undatedItems.append(item)
                continue
            }
            let comps = calendar.dateComponents([.year, .month], from: wDate)
            let year = comps.year ?? 1970
            let month = comps.month ?? 1
            let key = String(format: "%04d-%02d", year, month)
            let monthStart = calendar.date(from: comps) ?? wDate

            if datedBuckets[key] == nil {
                let rawTitle = formatter.string(from: monthStart)
                let capitalized = rawTitle.prefix(1).uppercased() + rawTitle.dropFirst()
                datedBuckets[key] = (title: capitalized, sortDate: monthStart, items: [item])
            } else {
                datedBuckets[key]?.items.append(item)
            }
        }

        var result: [DiarySection] = datedBuckets.map { key, value in
            let sorted = value.items.sorted { lhs, rhs in
                (lhs.watchedDate ?? .distantPast) > (rhs.watchedDate ?? .distantPast)
            }
            return DiarySection(
                id: key,
                title: value.title,
                sortDate: value.sortDate,
                items: sorted
            )
        }
        .sorted { ($0.sortDate ?? .distantPast) > ($1.sortDate ?? .distantPast) }

        if !undatedItems.isEmpty {
            let sortedUndated = undatedItems.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            result.append(
                DiarySection(
                    id: "undated",
                    title: L10n.noDate,
                    sortDate: nil,
                    items: sortedUndated
                )
            )
        }

        return result
    }

    private var globallySortedItems: [Movie] {
        switch currentSort {
        case .date:
            return filteredItems
        case .myRating:
            return filteredItems.sorted { lhs, rhs in
                switch (lhs.userRating, rhs.userRating) {
                case let (l?, r?):
                    return l == r
                        ? lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                        : l > r
                case (.some, .none): return true
                case (.none, .some): return false
                case (.none, .none):
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
            }
        case .imdb:
            return filteredItems.sorted { lhs, rhs in
                let l = lhs.verifiedIMDbRating ?? lhs.displayTMDBRating
                let r = rhs.verifiedIMDbRating ?? rhs.displayTMDBRating
                switch (l, r) {
                case let (lv?, rv?):
                    return lv == rv
                        ? lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                        : lv > rv
                case (.some, .none): return true
                case (.none, .some): return false
                case (.none, .none):
                    return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                }
            }
        case .title:
            return filteredItems.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }
    }

    private func formatRowDate(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = AppSettings.shared.appLanguage.locale
        df.dateStyle = .short
        df.timeStyle = .none
        return df.string(from: date)
    }

    var body: some View {
        let snapshot = stats

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Sleek single-row summary strip (same single-source-of-truth stats as Profile!)
                    compactSummaryStrip(snapshot)

                    mediaTypeFilterBar

                    if filteredItems.isEmpty {
                        emptyWatchedState
                            .padding(.top, 42)
                    } else if currentSort == .date {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            ForEach(dateSections) { section in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(section.title)
                                            .font(.headline)
                                            .foregroundStyle(AppTheme.textPrimary)

                                        Spacer()

                                        Text(L10n.entries(section.items.count))
                                            .font(.caption.weight(.medium))
                                            .monospacedDigit()
                                            .foregroundStyle(AppTheme.textTertiary)
                                    }
                                    .padding(.horizontal, 2)

                                    VStack(spacing: 10) {
                                        ForEach(section.items) { item in
                                            watchedLinkRow(item)
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(globallySortedItems) { item in
                                watchedLinkRow(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.tabWatched)
            .toolbar(.visible, for: .tabBar)
            .searchable(
                text: $searchQuery,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: L10n.watchedSearchPrompt
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(L10n.sorting, selection: $sortRaw) {
                            ForEach(WatchedSort.allCases) { option in
                                Label(option.localizedTitle, systemImage: option.symbol)
                                    .tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .foregroundStyle(currentSort != .date ? AppTheme.accent : AppTheme.textPrimary)
                    }
                    .accessibilityLabel(L10n.sort)
                }
            }
        }
    }

    // MARK: - Single-Row Summary Strip
    private func compactSummaryStrip(_ snapshot: LibraryStatsSnapshot) -> some View {
        HStack(spacing: 8) {
            Text("\(snapshot.watchedCount) \(L10n.watchedLower)")
                .foregroundStyle(AppTheme.textPrimary)
                .fontWeight(.semibold)

            Text("•")
                .foregroundStyle(AppTheme.textTertiary)

            HStack(spacing: 3) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppTheme.warmGold)
                Text("Ø \(snapshot.formattedAverageRating)")
                    .foregroundStyle(AppTheme.textSecondary)
            }

            Text("•")
                .foregroundStyle(AppTheme.textTertiary)

            Text(snapshot.formattedWatchDuration)
                .foregroundStyle(AppTheme.textSecondary)

            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    // MARK: - Liquid Glass Filter Pills
    private var mediaTypeFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(MediaTypeFilter.allCases) { option in
                        let isSelected = mediaTypeFilter == option
                        Button {
                            Haptics.selection()
                            withAnimation(.snappy(duration: 0.2)) {
                                mediaTypeFilter = option
                            }
                        } label: {
                            Text(option.localizedTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? Color.black : AppTheme.textPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7.5)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .floatingGlassCapsule(isSelected: isSelected, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Row Builder
    private func watchedLinkRow(_ item: Movie) -> some View {
        let transitionID = "watched-\(item.id.uuidString)"
        return NavigationLink {
            MediaDetailView(movie: item)
                .applyZoomTransition(sourceID: transitionID, in: zoomNamespace)
        } label: {
            watchedRow(item)
                .matchedTransitionSource(id: transitionID, in: zoomNamespace)
        }
        .buttonStyle(.plain)
    }

    private func watchedRow(_ item: Movie) -> some View {
        HStack(alignment: .center, spacing: 12) {
            CachedPosterView(
                urlString: item.posterURL,
                fallbackTitle: item.title,
                cornerRadius: 8,
                mediaType: item.mediaType,
                showFallbackTitle: false
            )
            .frame(width: 52, height: 78)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)

                    if item.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(AppTheme.favorite)
                    }

                    Spacer(minLength: 4)

                    if let wDate = item.watchedDate {
                        Text(formatRowDate(wDate))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textTertiary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                HStack(spacing: 6) {
                    if item.isSeries {
                        MediaTypeBadge(mediaType: .tv, compact: true)
                    }

                    MediaScoreBadge(
                        imdbScore: item.verifiedIMDbRating,
                        tmdbScore: item.displayTMDBRating,
                        compact: true
                    )

                    if let myRating = item.userRating {
                        PersonalRatingBadge(rating: myRating, compact: true)
                    }

                    if !item.yearText.isEmpty {
                        Text(item.yearText)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                let trimmedComment = item.userComment.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedComment.isEmpty {
                    Text(trimmedComment)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(11)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
        .contentShape(Rectangle())
    }

    private var emptyWatchedState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(AppTheme.textTertiary)

            Text(watchedItems.isEmpty ? L10n.watchedEmptyTitle : L10n.noMatches)
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            Text(watchedItems.isEmpty ? L10n.watchedEmptySubtitle : L10n.emptyFilterMessage)
                .font(.subheadline)
                .foregroundStyle(AppTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
    }
}
