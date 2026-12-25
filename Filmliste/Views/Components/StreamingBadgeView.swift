import SwiftUI

/// Compact rounded-square streaming service badges matching the poster overlays in Screenshot 1
struct StreamingBadgeView: View {
    let provider: StreamingProvider
    var size: CGFloat = 24

    var body: some View {
        let style = BrandStyle.resolve(for: provider.name)
        ZStack {
            if case .generic = style, let logoURL = provider.logoURL, !logoURL.isEmpty {
                CachedPosterView(urlString: logoURL, cornerRadius: size * 0.24)
            } else {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(style.background)
                Text(style.label)
                    .font(.system(size: style.fontSize(for: size), weight: .heavy, design: .rounded))
                    .foregroundStyle(style.foreground)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, 2)
            }
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
        )
        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
    }

    private enum BrandStyle {
        case netflix
        case prime
        case appleTV
        case disney
        case wow
        case paramount
        case blueTV
        case generic(String)

        static func resolve(for name: String) -> BrandStyle {
            let lower = name.lowercased()
            if lower.contains("netflix") { return .netflix }
            if lower.contains("prime") || lower.contains("amazon") { return .prime }
            if lower.contains("apple") { return .appleTV }
            if lower.contains("disney") { return .disney }
            if lower.contains("wow") || lower.contains("sky") { return .wow }
            if lower.contains("paramount") { return .paramount }
            if lower.contains("blue") { return .blueTV }
            return .generic(String(name.prefix(3)).uppercased())
        }

        var background: Color {
            switch self {
            case .netflix: return Color(red: 0.08, green: 0.08, blue: 0.09)
            case .prime: return Color(red: 0.00, green: 0.56, blue: 0.89)
            case .appleTV: return Color(red: 0.11, green: 0.11, blue: 0.12)
            case .disney: return Color(red: 0.04, green: 0.13, blue: 0.34)
            case .wow: return Color(red: 0.06, green: 0.18, blue: 0.18)
            case .paramount: return Color(red: 0.00, green: 0.39, blue: 0.96)
            case .blueTV: return Color(red: 0.05, green: 0.24, blue: 0.55)
            case .generic: return Color(red: 0.18, green: 0.16, blue: 0.14)
            }
        }

        var foreground: Color {
            switch self {
            case .netflix: return Color(red: 0.90, green: 0.04, blue: 0.08)
            case .wow: return Color(red: 0.32, green: 0.92, blue: 0.78)
            default: return .white
            }
        }

        var label: String {
            switch self {
            case .netflix: return "N"
            case .prime: return "prime"
            case .appleTV: return "tv"
            case .disney: return "D+"
            case .wow: return "WOW"
            case .paramount: return "P+"
            case .blueTV: return "blue"
            case .generic(let short): return short
            }
        }

        func fontSize(for box: CGFloat) -> CGFloat {
            switch self {
            case .netflix: return box * 0.56
            case .prime, .wow, .blueTV: return box * 0.32
            case .appleTV, .disney, .paramount, .generic: return box * 0.40
            }
        }
    }
}
