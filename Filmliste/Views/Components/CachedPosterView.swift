import SwiftUI
import UIKit

struct CachedPosterView: View {
    let urlString: String
    var fallbackTitle: String = ""
    var cornerRadius: CGFloat = AppTheme.posterRadius
    var mediaType: MediaType = .movie
    var showFallbackTitle: Bool = true

    @State private var loadedImage: UIImage?
    @State private var loadedURL: String = ""

    private var cleanURL: String {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedImage: UIImage? {
        if let loadedImage, loadedURL == cleanURL {
            return loadedImage
        }
        guard !cleanURL.isEmpty else { return nil }
        return ImageCacheService.shared.cachedMemoryImage(for: cleanURL)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [AppTheme.surfaceElevated, AppTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let uiImage = resolvedImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    placeholderContent(size: proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: cleanURL) {
            await loadIfNeeded()
        }
    }

    @ViewBuilder
    private func placeholderContent(size: CGSize) -> some View {
        let isTiny = min(size.width, size.height) < 52
        VStack(spacing: isTiny ? 0 : 8) {
            Image(systemName: mediaType.symbol)
                .font(.system(size: isTiny ? max(11, min(size.width, size.height) * 0.42) : 22, weight: .medium))
                .foregroundStyle(AppTheme.textTertiary)

            if showFallbackTitle && !isTiny && !fallbackTitle.isEmpty {
                Text(fallbackTitle)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
            }
        }
    }

    private func loadIfNeeded() async {
        let target = cleanURL
        guard !target.isEmpty else {
            loadedImage = nil
            loadedURL = ""
            return
        }
        if let cached = ImageCacheService.shared.cachedMemoryImage(for: target) {
            loadedImage = cached
            loadedURL = target
            return
        }
        if let fetched = await ImageCacheService.shared.image(for: target), !Task.isCancelled {
            loadedImage = fetched
            loadedURL = target
        }
    }
}
