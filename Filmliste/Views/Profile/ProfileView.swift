import Charts
import SwiftData
import SwiftUI

struct ProfileView: View {
    @Query(sort: \Movie.addedAt, order: .reverse) private var items: [Movie]

    @State private var showingSettings: Bool = false
    @State private var genreScope: StatsScope = .all

    private var stats: LibraryStatsSnapshot {
        LibraryStatsService.compute(from: items)
    }

    var body: some View {
        let snapshot = stats
        let regionCode = AppSettings.shared.watchRegion

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    summaryStatsGrid(snapshot)
                    ratingDistributionCard(snapshot)
                    favoriteGenresCard(snapshot)
                    streamingCoverageCard(snapshot, regionCode: regionCode)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(L10n.tabProfile)
            .navigationBarTitleDisplayMode(.large)
            .toolbar(.visible, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(AppTheme.textPrimary)
                    }
                    .accessibilityLabel(L10n.settings)
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }

    // MARK: - 1. 2x2 Summary Stat Cards (Unified Single Source of Truth)
    private func summaryStatsGrid(_ snapshot: LibraryStatsSnapshot) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]

        return LazyVGrid(columns: columns, spacing: 12) {
            statCard(
                title: L10n.tabLibrary,
                symbol: "square.grid.2x2.fill",
                value: "\(snapshot.totalCount)",
                subtitle: "\(L10n.movies(snapshot.movieCount)) • \(L10n.series(snapshot.seriesCount))"
            )

            statCard(
                title: L10n.tabWatched,
                symbol: "checkmark.circle.fill",
                value: "\(snapshot.watchedCount)",
                subtitle: L10n.percentComplete(snapshot.completionPercent)
            )

            statCard(
                title: L10n.watchlist,
                symbol: "bookmark.fill",
                value: "\(snapshot.watchlistCount)",
                subtitle: L10n.stillOpen
            )

            statCard(
                title: L10n.watchTime,
                symbol: "clock.fill",
                value: snapshot.formattedWatchDuration,
                subtitle: L10n.watchedTitles(snapshot.watchedCount)
            )
        }
    }

    private func statCard(
        title: String,
        symbol: String,
        value: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppTheme.accent)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(subtitle)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 2. Average Rating & Swift Charts Vertical Histogram
    private func ratingDistributionCard(_ snapshot: LibraryStatsSnapshot) -> some View {
        let maxCount = max(1, snapshot.ratingBuckets.map { $0.count }.max() ?? 1)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.averageRating)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)

                    if let avg = snapshot.averageRating {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(AppTheme.warmGold)
                            Text("Ø \(RatingFormatter.average(avg)) / 10")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textPrimary)
                        }
                        .lineLimit(1)
                    } else {
                        Text(L10n.noRatingsYet)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }

                Spacer(minLength: 8)

                Text(L10n.fromRatings(snapshot.ratedCount))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if snapshot.ratedCount > 0 {
                Chart(snapshot.ratingBuckets) { bucket in
                    BarMark(
                        x: .value("Range", bucket.label),
                        y: .value("Count", bucket.count)
                    )
                    .foregroundStyle(AppTheme.accent.gradient)
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 4) {
                        Text("\(bucket.count)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(bucket.count > 0 ? AppTheme.textPrimary : AppTheme.textTertiary)
                    }
                }
                .chartYScale(domain: 0...max(2, Int(ceil(Double(maxCount) * 1.28))))
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .automatic) { value in
                        AxisValueLabel {
                            if let label = value.as(String.self) {
                                Text(label)
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .frame(height: 124)
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    // MARK: - 3. Favorite Genres (All / Watched Toggle)
    private func favoriteGenresCard(_ snapshot: LibraryStatsSnapshot) -> some View {
        let genres = snapshot.topGenres(scope: genreScope)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(L10n.favoriteGenres)
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Picker("", selection: $genreScope) {
                    ForEach(StatsScope.allCases) { scope in
                        Text(scope.localizedTitle).tag(scope)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 156)
                .onChange(of: genreScope) { _, _ in
                    Haptics.selection()
                }
            }

            if genres.isEmpty {
                Text(L10n.favoriteGenresEmpty)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
            } else {
                VStack(spacing: 11) {
                    ForEach(genres) { stat in
                        let pct = Int((stat.ratio * 100.0).rounded())
                        VStack(spacing: 5) {
                            HStack {
                                Text(L10n.genre(stat.name))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(stat.count) • \(pct)%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.surfaceElevated)
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.accent)
                                        .frame(width: max(6, proxy.size.width * stat.ratio))
                                }
                            }
                            .frame(height: 7)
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

    // MARK: - 4. Streaming Coverage (CH)
    private func streamingCoverageCard(_ snapshot: LibraryStatsSnapshot, regionCode: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.streamingCoverage(region: regionCode))
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(L10n.tabLibrary)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
            }

            VStack(spacing: 11) {
                ForEach(snapshot.providerCoverage) { stat in
                    HStack(spacing: 10) {
                        ProviderIconBadge(
                            provider: StreamingProvider(
                                id: stat.name,
                                name: stat.name,
                                logoURL: stat.logoURL
                            ),
                            size: 22,
                            cornerRadius: 5
                        )

                        VStack(spacing: 5) {
                            HStack {
                                Text(stat.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(stat.count) • \(stat.percent)%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.surfaceElevated)
                                    if stat.count > 0 {
                                        Capsule(style: .continuous)
                                            .fill(AppTheme.accent)
                                            .frame(width: max(6, proxy.size.width * stat.ratio))
                                    }
                                }
                            }
                            .frame(height: 7)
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
}
