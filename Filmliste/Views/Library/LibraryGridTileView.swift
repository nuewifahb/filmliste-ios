import SwiftUI

struct LibraryGridTileView: View {
    let item: Movie

    private var isCurrentlyIndexing: Bool {
        if item.isIndexing { return true }
        if let key = item.libraryKey, LibraryIndexer.shared.activeKeys.contains(key) {
            return true
        }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Strict 2:3 Poster Container — pixel-identical dimensions across every row
            Color.clear
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay {
                    CachedPosterView(
                        urlString: item.posterURL,
                        fallbackTitle: item.title,
                        cornerRadius: AppTheme.posterRadius,
                        mediaType: item.mediaType
                    )
                }
                .overlay(alignment: .top) {
                    HStack(alignment: .top) {
                        if item.isSeries {
                            MediaTypeBadge(mediaType: .tv, compact: true)
                        }
                        Spacer(minLength: 4)
                        if isCurrentlyIndexing {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                                .frame(width: 24, height: 24)
                                .posterOverlayClearGlassCircle(backingOpacity: 0.62)
                        } else if item.isFavorite {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.favorite)
                                .frame(width: 24, height: 24)
                                .posterOverlayClearGlassCircle(backingOpacity: 0.62)
                        }
                    }
                    .padding(8)
                }
                .overlay(alignment: .bottom) {
                    let hasScore = (item.verifiedIMDbRating ?? 0) > 0 || (item.displayTMDBRating ?? 0) > 0
                    if hasScore {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            HStack(alignment: .bottom, spacing: 6) {
                                MediaScoreBadge(
                                    imdbScore: item.verifiedIMDbRating,
                                    tmdbScore: item.displayTMDBRating,
                                    compact: true
                                )
                                Spacer(minLength: 4)
                            }
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                            .padding(.top, 24)
                            .background(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(0.0),
                                        Color.black.opacity(0.55),
                                        Color.black.opacity(0.84)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.posterRadius, style: .continuous))

            // Fixed-height 48pt footer so every card in every row aligns strictly
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    if let rating = item.userRating {
                        PersonalRatingBadge(rating: rating, compact: true)
                    } else {
                        Text(item.yearText.isEmpty ? item.mediaType.localizedLabel : item.yearText)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(1)

                        if item.isWatched {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppTheme.accent)
                        }
                    }

                    Spacer(minLength: 4)

                    ProviderIconsRow(
                        providers: item.streamingProviders,
                        maxVisible: item.userRating != nil ? 2 : 3,
                        iconSize: 18,
                        cornerRadius: 4.5
                    )
                }
            }
            .frame(height: 48, alignment: .top)
        }
        .contentShape(Rectangle())
    }
}
