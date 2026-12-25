import SwiftUI

struct WatchedMovieRowView: View {
    let movie: Movie

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "de_CH")
        df.dateFormat = "dd. MMM"
        return df
    }()

    private var shortDateString: String {
        guard let date = movie.watchedDate else { return "Gesehen" }
        return Self.shortDateFormatter.string(from: date)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Left Poster with bottom checkmark date pill
            ZStack(alignment: .bottom) {
                CachedPosterView(
                    urlString: movie.posterURL,
                    fallbackTitle: movie.title,
                    cornerRadius: 10
                )
                .frame(width: 72, height: 104)

                HStack(spacing: 3) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(shortDateString)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(.black.opacity(0.72), in: Capsule(style: .continuous))
                .padding(.bottom, 5)
            }
            .frame(width: 72, height: 104)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
            )

            // Right Details
            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                HStack(spacing: 4) {
                    Text("Gesehen am \(shortDateString)")
                    if movie.isRewatch {
                        Text("• Re-Watch")
                            .foregroundStyle(CinemaTheme.warmBronze)
                    }
                }
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(CinemaTheme.textSecondary)

                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.gold)

                    HStack(spacing: 0) {
                        Text(movie.formattedUserRatingCompact)
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)
                        Text("/5")
                            .font(.system(size: 13))
                            .foregroundStyle(CinemaTheme.textSecondary)
                    }

                    if movie.userRating != nil {
                        Text("• Meine Bewertung")
                            .font(.system(size: 12.5))
                            .foregroundStyle(CinemaTheme.textSecondary)
                    }
                }

                if !movie.userComment.isEmpty {
                    Text(movie.userComment.count > 18 ? "Kommentar: \(movie.userComment)" : movie.userComment)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(2)
                }

                if let footer = secondaryMetadataLine {
                    Text(footer)
                        .font(.system(size: 12.5))
                        .foregroundStyle(CinemaTheme.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var secondaryMetadataLine: String? {
        let providers = movie.streamingProviders
        if !providers.isEmpty {
            let names = providers.prefix(2).map(\.name).joined(separator: ", ")
            return "Streaming: \(names)"
        }
        if !movie.director.isEmpty {
            return "Regie: \(movie.director)"
        }
        return nil
    }
}
