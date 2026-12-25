import SwiftUI
import UIKit

/// Zero-flicker poster image view backed by memory + disk cache
struct CachedPosterView: View {
    let urlString: String
    var fallbackTitle: String = ""
    var cornerRadius: CGFloat = 12

    @State private var uiImage: UIImage?

    var body: some View {
        ZStack {
            if let resolved = uiImage ?? ImageCacheService.shared.cachedMemoryImage(for: urlString) {
                Image(uiImage: resolved)
                    .resizable()
                    .scaledToFill()
            } else {
                fallbackArtwork
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: urlString) {
            guard !urlString.isEmpty else {
                uiImage = nil
                return
            }
            if let mem = ImageCacheService.shared.cachedMemoryImage(for: urlString) {
                uiImage = mem
                return
            }
            uiImage = await ImageCacheService.shared.image(for: urlString)
        }
    }

    private var fallbackArtwork: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.14, blue: 0.10),
                    Color(red: 0.08, green: 0.07, blue: 0.06)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 6) {
                Image(systemName: "film")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(CinemaTheme.warmBronze.opacity(0.75))
                if !fallbackTitle.isEmpty {
                    Text(fallbackTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 8)
                }
            }
        }
    }
}
