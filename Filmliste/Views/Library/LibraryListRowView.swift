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
        parts.append(item.mediaType.label)
        if let firstGenre = item.genres.first, !firstGenre.isEmpty {
            parts.append(firstGenre)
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
                        .padding(4)
                        .background(Color.black.opacity(0.65), in: Circle())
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
                    if let imdb = item.imdbRating, imdb > 0 {
                        IMDbBadge(score: imdb, isEstimated: item.imdbIsEstimated, compact: true)
                    }

                    if let myRating = item.userRating {
                        PersonalRatingBadge(rating: myRating, compact: true)
                    }

                    if item.isSeries && !item.seriesSummary.isEmpty {
                        Text(item.seriesSummary)
                            .font(.caption2)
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
                    iconSize: 20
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
