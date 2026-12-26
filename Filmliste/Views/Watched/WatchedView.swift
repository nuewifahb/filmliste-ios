import SwiftUI
import SwiftData

struct WatchedView: View {
    @Query(
        filter: #Predicate<Movie> { $0.isWatched },
        sort: \Movie.watchedDate,
        order: .reverse
    ) private var watchedItems: [Movie]

    @State private var mediaTypeFilter: MediaTypeFilter = .all
    @State private var searchQuery: String = ""

    private struct MonthGroup: Identifiable {
        let id: String
        let title: String
        let sortDate: Date
        let items: [Movie]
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

    private var monthGroups: [MonthGroup] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_CH")
        formatter.dateFormat = "MMMM yyyy"

        var buckets: [String: (title: String, sortDate: Date, items: [Movie])] = [:]

        for item in filteredItems {
            let effectiveDate = item.watchedDate ?? item.addedAt
            let comps = calendar.dateComponents([.year, .month], from: effectiveDate)
            let year = comps.year ?? 1970
            let month = comps.month ?? 1
            let key = String(format: "%04d-%02d", year, month)
            let monthStart = calendar.date(from: comps) ?? effectiveDate

            if buckets[key] == nil {
                let rawTitle = formatter.string(from: monthStart)
                let capitalized = rawTitle.prefix(1).uppercased() + rawTitle.dropFirst()
                buckets[key] = (title: capitalized, sortDate: monthStart, items: [item])
            } else {
                buckets[key]?.items.append(item)
            }
        }

        return buckets.map { key, value in
            let sortedItems = value.items.sorted { lhs, rhs in
                (lhs.watchedDate ?? lhs.addedAt) > (rhs.watchedDate ?? rhs.addedAt)
            }
            return MonthGroup(
                id: key,
                title: value.title,
                sortDate: value.sortDate,
                items: sortedItems
            )
        }
        .sorted { $0.sortDate > $1.sortDate }
    }

    // MARK: - Summary Stats
    private var moviesCount: Int {
        watchedItems.filter { $0.mediaType == .movie }.count
    }

    private var seriesCount: Int {
        watchedItems.filter { $0.mediaType == .tv }.count
    }

    private var averagePersonalRatingText: String {
        let ratings = watchedItems.compactMap { $0.userRating }
        guard !ratings.isEmpty else { return "–" }
        let avg = ratings.reduce(0.0, +) / Double(ratings.count)
        return "\(RatingFormatter.average(avg))/10"
    }

    private var totalWatchedDurationText: String {
        let totalMinutes = watchedItems.reduce(0) { $0 + $1.watchedMinutes }
        guard totalMinutes > 0 else { return "0 Std." }
        let totalHours = totalMinutes / 60
        let days = totalHours / 24
        let remHours = totalHours % 24
        if days > 0 {
            return remHours > 0 ? "\(days) Tg. \(remHours) Std." : "\(days) Tg."
        }
        let mins = totalMinutes % 60
        if totalHours > 0 {
            return "\(totalHours) Std."
        }
        return "\(mins) Min."
    }

    private static let rowDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_CH")
        df.dateFormat = "dd.MM.yyyy"
        return df
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statsHeaderCard

                    mediaTypeFilterBar

                    if filteredItems.isEmpty {
                        emptyWatchedState
                            .padding(.top, 36)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 22) {
                            ForEach(monthGroups) { group in
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(group.title)
                                            .font(.headline)
                                            .foregroundStyle(AppTheme.textPrimary)

                                        Spacer()

                                        Text(group.items.count == 1 ? "1 Eintrag" : "\(group.items.count) Einträge")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(AppTheme.textTertiary)
                                    }
                                    .padding(.horizontal, 4)

                                    VStack(spacing: 10) {
                                        ForEach(group.items) { item in
                                            NavigationLink {
                                                MediaDetailView(movie: item)
                                            } label: {
                                                watchedRow(item)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("Gesehen")
            .searchable(
                text: $searchQuery,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: "Verlauf durchsuchen"
            )
        }
    }

    // MARK: - Stats Header
    private var statsHeaderCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                statCell(
                    title: "Gesehen",
                    value: "\(watchedItems.count)",
                    subtitle: "\(moviesCount) Filme • \(seriesCount) Serien"
                )

                statCell(
                    title: "Ø Bewertung",
                    value: averagePersonalRatingText,
                    subtitle: "Persönlicher Schnitt"
                )
            }

            HStack(spacing: 10) {
                statCell(
                    title: "Gesamtlaufzeit",
                    value: totalWatchedDurationText,
                    subtitle: "Geschaute Spielzeit"
                )

                statCell(
                    title: "Favoriten",
                    value: "\(watchedItems.filter { $0.isFavorite }.count)",
                    subtitle: "Mit Herz markiert"
                )
            }
        }
    }

    private func statCell(title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AppTheme.textTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - Media Type Filter Pills
    private var mediaTypeFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(MediaTypeFilter.allCases) { option in
                let isSelected = mediaTypeFilter == option
                Button {
                    Haptics.selection()
                    withAnimation(.snappy(duration: 0.2)) {
                        mediaTypeFilter = option
                    }
                } label: {
                    Text(option.rawValue)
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
            Spacer()
        }
    }

    // MARK: - Watched Row
    private func watchedRow(_ item: Movie) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CachedPosterView(
                urlString: item.posterURL,
                fallbackTitle: item.title,
                cornerRadius: 8,
                mediaType: item.mediaType,
                showFallbackTitle: false
            )
            .frame(width: 56, height: 84)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(1)

                    if item.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(AppTheme.favorite)
                    }

                    Spacer(minLength: 4)

                    Text(Self.rowDateFormatter.string(from: item.watchedDate ?? item.addedAt))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textTertiary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                HStack(spacing: 6) {
                    if item.isSeries {
                        MediaTypeBadge(mediaType: .tv, compact: true)
                    }

                    if let imdb = item.imdbRating, imdb > 0 {
                        IMDbBadge(score: imdb, isEstimated: item.imdbIsEstimated, compact: true)
                    }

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
                    Text("«\(trimmedComment)»")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(2)
                        .padding(.top, 1)
                }
            }
        }
        .padding(12)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private var emptyWatchedState: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(AppTheme.textTertiary)

            Text(watchedItems.isEmpty ? "Noch nichts als gesehen markiert" : "Keine Treffer")
                .font(.headline)
                .foregroundStyle(AppTheme.textPrimary)

            Text(
                watchedItems.isEmpty
                    ? "Markiere Filme oder Serien als gesehen, um dein chronologisches Tagebuch aufzubauen."
                    : "Passe deine Suche oder den gewählten Medientyp an."
            )
            .font(.subheadline)
            .foregroundStyle(AppTheme.textSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
    }
}
