import SwiftUI
import UIKit

struct CachedPosterView: View {
    let urlString: String
    var fallbackTitle: String = ""
    var cornerRadius: CGFloat = AppTheme.posterRadius
    var mediaType: MediaType = .movie
    var showFallbackTitle: Bool = true
    var isCompact: Bool = false

    @State private var loadedImage: UIImage?
    @State private var loadedURL: String = ""

    private var cleanURL: String {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var resolvedImage: UIImage? {
        guard !cleanURL.isEmpty else { return nil }
        if let loadedImage, loadedURL == cleanURL {
            return loadedImage
        }
        return ImageCacheService.shared.cachedMemoryImage(for: cleanURL)
    }

    var body: some View {
        Color.clear
            .overlay {
                LinearGradient(
                    colors: [AppTheme.surfaceElevated, AppTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .overlay {
                if let uiImage = resolvedImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholderContent
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .task(id: cleanURL) {
                await loadIfNeeded()
            }
    }

    private var placeholderContent: some View {
        VStack(spacing: isCompact ? 0 : 8) {
            Image(systemName: mediaType.symbol)
                .font(.system(size: isCompact ? 16 : 22, weight: .medium))
                .foregroundStyle(AppTheme.textTertiary)

            if showFallbackTitle && !isCompact && !fallbackTitle.isEmpty {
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
        if loadedURL != target {
            loadedImage = nil
            loadedURL = ""
        }
        if let fetched = await ImageCacheService.shared.image(for: target), !Task.isCancelled {
            loadedImage = fetched
            loadedURL = target
        }
    }
}
