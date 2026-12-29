import SwiftUI

struct LibraryListRowView: View {
    let item: Movie

    private var isCurrentlyIndexing: Bool {
        if item.isIndexing { return true }
        if let key = item.libraryKey, LibraryIndexer.shared.activeKeys.contains(key) {
            return true
        }
        return false
    }

    private var subtitleLine: String {
        var parts: [String] = []
        if !item.yearText.isEmpty {
            parts.append(item.yearText)
        }
        parts.append(item.mediaType.localizedLabel)
        if let firstGenre = item.genres.first, !firstGenre.isEmpty {
            parts.append(L10n.genre(firstGenre))
        }
        return parts.joined(separator: " • ")
    }

    var body: some View {
        HStack(spacing: 12) {
            // 2:3 Poster Thumbnail (56 x 84)
            ZStack(alignment: .topTrailing) {
                CachedPosterView(
                    urlString: item.posterURL,
                    fallbackTitle: item.title,
                    cornerRadius: 8,
                    mediaType: item.mediaType,
                    showFallbackTitle: false
                )
                .frame(width: 56, height: 84)

                if isCurrentlyIndexing {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                        .frame(width: 20, height: 20)
                        .posterOverlayClearGlassCircle(backingOpacity: 0.65)
                        .padding(4)
                }
            }

            // Center Metadata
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

                    if item.isWatched {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                    }
                }

                Text(subtitleLine)
                    .font(.caption)
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    MediaScoreBadge(
                        imdbScore: item.verifiedIMDbRating,
                        tmdbScore: item.displayTMDBRating,
                        compact: true
                    )

                    if let myRating = item.userRating {
                        PersonalRatingBadge(rating: myRating, compact: true)
                    }

                    if item.isSeries && !item.seriesSummary.isEmpty {
                        Text(item.seriesSummary)
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textTertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            // Trailing Streaming Providers & Chevron
            VStack(alignment: .trailing, spacing: 8) {
                ProviderIconsRow(
                    providers: item.streamingProviders,
                    maxVisible: 3,
                    iconSize: 18,
                    cornerRadius: 4.5
                )

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppTheme.textTertiary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
