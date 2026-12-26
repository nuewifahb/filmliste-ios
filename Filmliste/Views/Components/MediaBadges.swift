import SwiftUI
import UIKit

// MARK: - IMDb Gold Rating Pill
struct IMDbBadge: View {
    let score: Double?
    var isEstimated: Bool = false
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
            .accessibilityLabel("IMDb \(RatingFormatter.imdb(score))\(isEstimated ? ", Schätzung" : "")")
        }
    }
}

// MARK: - Media Type Pill (Serie / Film)
struct MediaTypeBadge: View {
    let mediaType: MediaType
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 3 : 4) {
            Image(systemName: mediaType.symbol)
                .font(.system(size: compact ? 8.5 : 10, weight: .semibold))
            Text(mediaType.label)
                .font(.system(size: compact ? 9.5 : 11, weight: .semibold))
        }
        .foregroundStyle(AppTheme.textPrimary.opacity(0.92))
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            Color.black.opacity(compact ? 0.68 : 0.0),
            in: Capsule(style: .continuous)
        )
        .background(
            AppTheme.surfaceTertiary.opacity(compact ? 0.72 : 1.0),
            in: Capsule(style: .continuous)
        )
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Personal 1-10 Rating Pill
struct PersonalRatingBadge: View {
    let rating: Double
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 2.5 : 3.5) {
            Image(systemName: "star.fill")
                .font(.system(size: compact ? 8.5 : 10, weight: .bold))
                .foregroundStyle(AppTheme.accent)
            Text(RatingFormatter.outOfTen(rating))
                .font(.system(size: compact ? 10 : 11.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textPrimary)
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 2.5 : 3.5)
        .background(
            (compact ? Color.black.opacity(0.75) : AppTheme.surfaceElevated),
            in: RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
        )
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Eigene Bewertung \(RatingFormatter.outOfTen(rating))")
    }
}

// MARK: - CH Streaming Provider Icons Row
struct ProviderIconsRow: View {
    let providers: [StreamingProvider]
    var maxVisible: Int = 3
    var iconSize: CGFloat = 20

    private var uniqueProviders: [StreamingProvider] {
        // Prioritize streaming (flatrate/free/ads) first, then unique fallback providers if none stream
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
                    ProviderIconBadge(provider: provider, size: iconSize)
                }

                if overflow > 0 {
                    Text("+\(overflow)")
                        .font(.system(size: max(9, iconSize * 0.48), weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.textSecondary)
                        .padding(.horizontal, 5)
                        .frame(height: iconSize)
                        .background(
                            AppTheme.surfaceElevated,
                            in: Capsule(style: .continuous)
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
    var size: CGFloat = 20

    @State private var logoImage: UIImage?

    private var cleanLogoURL: String {
        (provider.logoURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedLogo: UIImage? {
        if let logoImage { return logoImage }
        guard !cleanLogoURL.isEmpty else { return nil }
        return ImageCacheService.shared.cachedMemoryImage(for: cleanLogoURL)
    }

    var body: some View {
        Group {
            if let uiImage = resolvedLogo {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    AppTheme.providerColor(for: provider.name)
                    Text(AppTheme.providerMonogram(for: provider.name))
                        .font(.system(size: max(8, size * 0.44), weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.24), style: .continuous))
        .accessibilityLabel(provider.name)
        .task(id: cleanLogoURL) {
            let target = cleanLogoURL
            guard !target.isEmpty else { return }
            if let cached = ImageCacheService.shared.cachedMemoryImage(for: target) {
                logoImage = cached
                return
            }
            if let fetched = await ImageCacheService.shared.image(for: target), !Task.isCancelled {
                logoImage = fetched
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
            .foregroundStyle(isHighlight ? Color.black : AppTheme.textPrimary.opacity(0.9))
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
