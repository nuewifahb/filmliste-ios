import SwiftUI
import UIKit

struct MovieGridCardView: View {
    let movie: Movie

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fixed-aspect poster container prevents LazyVGrid width overflow
            Rectangle()
                .fill(CinemaTheme.cardSurfaceSecondary)
                .aspectRatio(0.77, contentMode: .fit)
                .overlay {
                    CachedPosterView(
                        urlString: movie.posterURL,
                        fallbackTitle: movie.title,
                        cornerRadius: 0
                    )
                }
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.68)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .frame(height: 64)
                }
                .overlay(alignment: .topTrailing) {
                    ratingBadge
                        .padding(8)
                }
                .overlay(alignment: .bottomLeading) {
                    let providers = movie.streamingProviders
                    if !providers.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(providers.prefix(3)) { provider in
                                StreamingBadgeView(provider: provider, size: 24)
                            }
                        }
                        .padding(9)
                    }
                }
                .clipped()

            // Card Footer
            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 4) {
                    if movie.userRating != nil {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(CinemaTheme.gold)
                        Text(movie.formattedScoreText)
                            .foregroundStyle(CinemaTheme.textSecondary)
                        Text("•")
                            .foregroundStyle(CinemaTheme.textMuted)
                    }
                    Text(String(movie.releaseYear))
                    if !movie.primaryGenre.isEmpty {
                        Text("•")
                            .foregroundStyle(CinemaTheme.textMuted)
                        Text(movie.primaryGenre)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if movie.hasMagnetLinks {
                        Image(systemName: "link")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(CinemaTheme.warmBronze)
                    }
                }
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(CinemaTheme.textSecondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CinemaTheme.cardSurface)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(CinemaTheme.borderSubtle, lineWidth: 1)
        )
    }

    private var ratingBadge: some View {
        HStack(spacing: 3.5) {
            Image(systemName: "star.fill")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(CinemaTheme.gold)
            Text(movie.formattedScoreText)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(.black.opacity(0.62), in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7)
        )
    }
}
