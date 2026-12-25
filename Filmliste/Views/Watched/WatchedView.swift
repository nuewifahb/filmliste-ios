import SwiftData
import SwiftUI

struct WatchedView: View {
    @Query(
        filter: #Predicate<Movie> { $0.isWatched == true },
        sort: \Movie.watchedDate,
        order: .reverse
    ) private var watchedMovies: [Movie]

    @State private var selectedSort: WatchedSortFilter = .chronological
    @State private var selectedMovie: Movie?

    // MARK: - Computed Stats
    private var totalHours: Int {
        let totalMinutes = watchedMovies.reduce(0) { $0 + max(0, $1.runtimeMinutes) }
        return Int((Double(totalMinutes) / 60.0).rounded())
    }

    private var averageRatingString: String {
        guard !watchedMovies.isEmpty else { return "0.0" }
        let scores = watchedMovies.map(\.displayScore)
        let avg = scores.reduce(0.0, +) / Double(scores.count)
        return String(format: "%.1f", avg)
    }

    private var topGenre: String {
        var counts: [String: Int] = [:]
        for movie in watchedMovies {
            for genre in movie.genres {
                counts[genre, default: 0] += 1
            }
        }
        return counts.max(by: { $0.value < $1.value })?.key ?? "Drama"
    }

    private var filteredWatchedMovies: [Movie] {
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: .now)

        switch selectedSort {
        case .chronological, .monthly:
            return watchedMovies.sorted { ($0.watchedDate ?? $0.addedAt) > ($1.watchedDate ?? $1.addedAt) }
        case .byRating:
            return watchedMovies.sorted { $0.displayScore > $1.displayScore }
        case .thisYear:
            return watchedMovies.filter {
                let date = $0.watchedDate ?? $0.addedAt
                return calendar.component(.year, from: date) == currentYear
            }
        case .rewatches:
            return watchedMovies.filter { $0.isRewatch || $0.isFavorite }
        }
    }

    private struct MonthBucket: Identifiable {
        let id: String
        let title: String
        let movies: [Movie]
    }

    private var groupedBuckets: [MonthBucket] {
        let list = filteredWatchedMovies
        guard selectedSort != .byRating else {
            return [MonthBucket(id: "top-rated", title: "Höchste Bewertung", movies: list)]
        }

        let cal = Calendar.current
        let now = Date.now
        let nowYear = cal.component(.year, from: now)
        let nowMonth = cal.component(.month, from: now)

        let prevDate = cal.date(byAdding: .month, value: -1, to: now) ?? now
        let prevYear = cal.component(.year, from: prevDate)
        let prevMonth = cal.component(.month, from: prevDate)

        let monthFormatter = DateFormatter()
        monthFormatter.locale = Locale(identifier: "de_CH")
        monthFormatter.dateFormat = "LLLL"

        var bucketsDict: [String: [Movie]] = [:]
        var orderedKeys: [String] = []
        var titles: [String: String] = [:]

        for movie in list {
            let date = movie.watchedDate ?? movie.addedAt
            let y = cal.component(.year, from: date)
            let m = cal.component(.month, from: date)
            let key = String(format: "%04d-%02d", y, m)

            if bucketsDict[key] == nil {
                orderedKeys.append(key)
                bucketsDict[key] = []

                let monthName = monthFormatter.string(from: date).capitalized
                if y == nowYear && m == nowMonth {
                    titles[key] = "Diesen Monat (\(monthName))"
                } else if y == prevYear && m == prevMonth {
                    titles[key] = "Letzter Monat (\(monthName))"
                } else if y == nowYear {
                    titles[key] = monthName
                } else {
                    titles[key] = "\(monthName) \(y)"
                }
            }
            bucketsDict[key]?.append(movie)
        }

        return orderedKeys.map { key in
            MonthBucket(
                id: key,
                title: titles[key] ?? key,
                movies: bucketsDict[key] ?? []
            )
        }
    }

    var body: some View {
        ZStack {
            CinemaTheme.ambientBackground

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    headerSection
                    statsCardsRow
                    sortChipsSection

                    if filteredWatchedMovies.isEmpty {
                        emptyWatchedView
                    } else {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(groupedBuckets) { bucket in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(bucket.title)
                                        .font(.system(size: 14.5, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.textSecondary)

                                    VStack(spacing: 8) {
                                        ForEach(Array(bucket.movies.enumerated()), id: \.element.id) { index, movie in
                                            Button {
                                                Haptics.light()
                                                selectedMovie = movie
                                            } label: {
                                                WatchedMovieRowView(movie: movie)
                                            }
                                            .buttonStyle(.plain)

                                            if index < bucket.movies.count - 1 {
                                                Divider()
                                                    .overlay(CinemaTheme.borderSubtle)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 104)
            }
        }
        .sheet(item: $selectedMovie) { movie in
            MovieDetailSheet(movie: movie)
        }
    }

    // MARK: - Header
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Gesehen")
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)

            HStack(spacing: 5) {
                Text("\(watchedMovies.count) Filme gesehen • \(totalHours) Stunden • Top-Genre: \(topGenre)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(CinemaTheme.textSecondary)
                    .lineLimit(1)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.gold)
            }
        }
    }

    // MARK: - Top 3 Stats Cards
    private var statsCardsRow: some View {
        HStack(spacing: 10) {
            statBox(value: "\(watchedMovies.count) Filme", subtitle: "Gesamt", showStar: false)
            statBox(value: "\(totalHours) Std.", subtitle: "Spielzeit", showStar: false)
            statBox(value: "Ø \(averageRatingString)", subtitle: "Schnitt", showStar: true)
        }
    }

    private func statBox(value: String, subtitle: String, showStar: Bool) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)

                if showStar {
                    Image(systemName: "star.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(CinemaTheme.gold)
                }
            }

            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .padding(.horizontal, 6)
        .cinemaCard(cornerRadius: 15)
    }

    // MARK: - 2-Row Filter Chips matching Screenshot 3
    private var sortChipsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([WatchedSortFilter.chronological, .byRating, .thisYear]) { filter in
                        FilterChipView(
                            title: filter.rawValue,
                            isSelected: selectedSort == filter
                        ) {
                            withAnimation(.snappy(duration: 0.2)) {
                                selectedSort = filter
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach([WatchedSortFilter.monthly, .rewatches]) { filter in
                    FilterChipView(
                        title: filter.rawValue,
                        isSelected: selectedSort == filter
                    ) {
                        withAnimation(.snappy(duration: 0.2)) {
                            selectedSort = filter
                        }
                    }
                }
            }
        }
    }

    private var emptyWatchedView: some View {
        VStack(spacing: 10) {
            Image(systemName: "eye.circle")
                .font(.system(size: 34))
                .foregroundStyle(CinemaTheme.warmBronze.opacity(0.75))
            Text("Noch keine gesehenen Filme in dieser Ansicht")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Text("Markiere Filme beim Hinzufügen oder in deiner Liste als gesehen.")
                .font(.system(size: 13))
                .foregroundStyle(CinemaTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(36)
        .cinemaCard(cornerRadius: 18)
    }
}
