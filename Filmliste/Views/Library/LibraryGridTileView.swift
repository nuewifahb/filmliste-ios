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
            // Strict 2:3 Poster Container — identical dimensions across every row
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
                                .padding(6)
                                .background(
                                    Color.black.opacity(0.65),
                                    in: Circle()
                                )
                        } else if item.isFavorite {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AppTheme.favorite)
                                .padding(6)
                                .background(
                                    Color.black.opacity(0.62),
                                    in: Circle()
                                )
                        }
                    }
                    .padding(8)
                }
                .overlay(alignment: .bottom) {
                    if (item.imdbRating ?? 0) > 0 || item.userRating != nil {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            HStack(alignment: .bottom, spacing: 6) {
                                if let imdb = item.imdbRating, imdb > 0 {
                                    IMDbBadge(score: imdb, isEstimated: item.imdbIsEstimated, compact: true)
                                }
                                Spacer(minLength: 4)
                                if let myRating = item.userRating {
                                    PersonalRatingBadge(rating: myRating, compact: true)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.bottom, 8)
                            .padding(.top, 22)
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

            // Fixed-height 46pt footer so every card in every row aligns to the pixel
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(item.yearText.isEmpty ? item.mediaType.label : item.yearText)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)

                    if item.isWatched {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                    }

                    Spacer(minLength: 4)

                    ProviderIconsRow(
                        providers: item.streamingProviders,
                        maxVisible: 3,
                        iconSize: 18
                    )
                }
            }
            .frame(height: 46, alignment: .top)
        }
        .contentShape(Rectangle())
    }
}
