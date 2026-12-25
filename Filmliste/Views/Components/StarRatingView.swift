import SwiftUI

/// Interactive 5-star rating control supporting 0.5 half-star and full-star steps
struct InteractiveStarRatingView: View {
    @Binding var rating: Double?
    var starSize: CGFloat = 20
    var spacing: CGFloat = 5

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(1...5, id: \.self) { index in
                starIcon(for: index)
                    .font(.system(size: starSize, weight: .semibold))
                    .foregroundStyle(CinemaTheme.gold)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.light()
                        let current = rating ?? 0
                        let full = Double(index)
                        let half = full - 0.5
                        if current == full {
                            rating = half
                        } else if current == half {
                            rating = (index == 1) ? nil : full
                        } else {
                            rating = full
                        }
                    }
            }
        }
    }

    private func starIcon(for index: Int) -> Image {
        let value = rating ?? 0
        let full = Double(index)
        if value >= full {
            return Image(systemName: "star.fill")
        } else if value >= full - 0.5 {
            return Image(systemName: "star.leadinghalf.filled")
        } else {
            return Image(systemName: "star")
        }
    }
}
