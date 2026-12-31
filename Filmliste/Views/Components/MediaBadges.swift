import SwiftUI
import UIKit

// MARK: - Verified IMDb Gold Rating Pill (ONLY for genuine IMDb/OMDb scores)
struct IMDbBadge: View {
    let score: Double?
    var compact: Bool = false

    var body: some View {
        if let score, score > 0 {
            HStack(spacing: compact ? 3 : 4) {
                Text("IMDb")
                    .font(.system(size: compact ? 9.5 : 11, weight: .black, design: .rounded))
                Text(RatingFormatter.imdb(score))
                    .font(.system(size: compact ? 10.5 : 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, compact ? 5.5 : 7.5)
            .padding(.vertical, compact ? 2.5 : 3.5)
            .background(
                AppTheme.imdbGold,
                in: RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("IMDb \(RatingFormatter.imdb(score))")
        }
    }
}

// MARK: - Honest TMDB Rating Pill (Used when genuine IMDb score is unavailable)
struct TMDBRatingBadge: View {
    let score: Double?
    var compact: Bool = false
    var showLabel: Bool = true

    var body: some View {
        if let score, score > 0 {
            HStack(spacing: compact ? 2.5 : 4) {
                if showLabel {
                    Text("TMDB")
                        .font(.system(size: compact ? 8.5 : 10.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppTheme.textSecondary)
                } else {
                    Image(systemName: "star.fill")
                        .font(.system(size: compact ? 8 : 10, weight: .bold))
                        .foregroundStyle(AppTheme.warmGold)
                }
                Text(RatingFormatter.imdb(score))
                    .font(.system(size: compact ? 10 : 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.textPrimary)
            }
            .padding(.horizontal, compact ? 5.5 : 7.5)
            .padding(.vertical, compact ? 2.5 : 3.5)
            .background(
                (compact ? Color.black.opacity(0.76) : AppTheme.surfaceElevated),
                in: RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("TMDB \(RatingFormatter.imdb(score))")
        }
    }
}

// MARK: - Smart Honest Score Badge (IMDb if verified, else neutral TMDB)
struct MediaScoreBadge: View {
    let imdbScore: Double?
    let tmdbScore: Double?
    var compact: Bool = false

    var body: some View {
        if let imdb = imdbScore, imdb > 0 {
            IMDbBadge(score: imdb, compact: compact)
        } else if let tmdb = tmdbScore, tmdb > 0 {
            TMDBRatingBadge(score: tmdb, compact: compact, showLabel: !compact)
        }
    }
}

// MARK: - Media Type Pill (Serie / Film | Series / Movie)
struct MediaTypeBadge: View {
    let mediaType: MediaType
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 3 : 4) {
            Image(systemName: mediaType.symbol)
                .font(.system(size: compact ? 8.5 : 10, weight: .semibold))
            Text(mediaType.localizedLabel)
                .font(.system(size: compact ? 9.5 : 11, weight: .semibold))
        }
        .foregroundStyle(AppTheme.textPrimary.opacity(0.94))
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            compact ? Color.black.opacity(0.76) : AppTheme.surfaceTertiary,
            in: Capsule(style: .continuous)
        )
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Personal 0.5-10 Rating Pill (Cinema Yellow Star)
struct PersonalRatingBadge: View {
    let rating: Double
    var compact: Bool = false
    var onDarkBackdrop: Bool = false

    var body: some View {
        HStack(spacing: compact ? 2.5 : 3.5) {
            Image(systemName: "star.fill")
                .font(.system(size: compact ? 8.5 : 10, weight: .bold))
                .foregroundStyle(AppTheme.warmGold)
            Text(RatingFormatter.outOfTen(rating))
                .font(.system(size: compact ? 10 : 11.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(onDarkBackdrop ? AppTheme.textPrimary : AppTheme.warmGold)
        }
        .padding(.horizontal, compact ? 5.5 : 7.5)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            onDarkBackdrop ? Color.black.opacity(0.76) : AppTheme.warmGold.opacity(0.14),
            in: RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
        )
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("\(L10n.myRating) \(RatingFormatter.outOfTen(rating))")
    }
}

// MARK: - Standardized CH Streaming Provider Icons Row
struct ProviderIconsRow: View {
    let providers: [StreamingProvider]
    var maxVisible: Int = 3
    var iconSize: CGFloat = 18
    var cornerRadius: CGFloat = 4.5

    private var uniqueProviders: [StreamingProvider] {
        let streamingOnly = providers.filter { $0.isStreaming }
        let source = streamingOnly.isEmpty ? providers : streamingOnly
        var seen = Set<String>()
        var result: [StreamingProvider] = []
        for provider in source {
            let key = provider.name.lowercased()
            if seen.insert(key).inserted {
                result.append(provider)
            }
        }
        return result
    }

    var body: some View {
        let items = uniqueProviders
        if !items.isEmpty {
            let visible = Array(items.prefix(maxVisible))
            let overflow = max(0, items.count - visible.count)

            HStack(spacing: 4) {
                ForEach(visible) { provider in
                    ProviderIconBadge(provider: provider, size: iconSize, cornerRadius: cornerRadius)
                }

                if overflow > 0 {
                    Text("+\(overflow)")
                        .font(.system(size: max(9, iconSize * 0.50), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 4.5)
                        .frame(minWidth: iconSize)
                        .frame(height: iconSize)
                        .background(
                            AppTheme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }
}

struct ProviderIconBadge: View {
    let provider: StreamingProvider
    var size: CGFloat = 18
    var cornerRadius: CGFloat = 4.5

    @State private var logoImage: UIImage?
    @State private var loadedURL: String = ""

    private var resolvedLogoURL: String {
        let stored = (provider.logoURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !stored.isEmpty { return stored }
        return AppTheme.defaultProviderLogoURL(for: provider.name) ?? ""
    }

    private var resolvedLogo: UIImage? {
        let target = resolvedLogoURL
        guard !target.isEmpty else { return nil }
        if let logoImage, loadedURL == target {
            return logoImage
        }
        return ImageCacheService.shared.cachedMemoryImage(for: target)
    }

    var body: some View {
        ZStack {
            // Standardized #141414 square app-icon container so dark icons (Netflix, Apple TV+) never float naked
            AppTheme.providerContainer

            if let uiImage = resolvedLogo {
                Image(uiImage: uiImage)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFill()
            } else {
                ZStack {
                    AppTheme.providerFallbackBackground(for: provider.name)
                    Text(AppTheme.providerMonogram(for: provider.name))
                        .font(.system(size: max(8, size * 0.50), weight: .black, design: .rounded))
                        .foregroundStyle(AppTheme.providerFallbackForeground(for: provider.name))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
        )
        .accessibilityLabel(provider.name)
        .task(id: resolvedLogoURL) {
            let target = resolvedLogoURL
            guard !target.isEmpty else {
                logoImage = nil
                loadedURL = ""
                return
            }
            if let cached = ImageCacheService.shared.cachedMemoryImage(for: target) {
                logoImage = cached
                loadedURL = target
                return
            }
            if loadedURL != target {
                logoImage = nil
                loadedURL = ""
            }
            if let fetched = await ImageCacheService.shared.image(for: target), !Task.isCancelled {
                logoImage = fetched
                loadedURL = target
            }
        }
    }
}

// MARK: - Technical Magnet Spec Pill
struct SpecPill: View {
    let label: String
    var isHighlight: Bool = false

    var body: some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(isHighlight ? Color.black : AppTheme.textPrimary.opacity(0.92))
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3)
            .background(
                isHighlight ? AppTheme.accent : AppTheme.surfaceTertiary,
                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
