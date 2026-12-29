import SwiftUI

enum AppTheme {
    // MARK: - Core OLED Dark Surfaces
    /// Pure OLED black `#000000`
    static let background = Color(red: 0.0, green: 0.0, blue: 0.0)
    /// Primary elevated card surface `#121214`
    static let surface = Color(red: 18.0 / 255.0, green: 18.0 / 255.0, blue: 20.0 / 255.0)
    /// Secondary elevated control / chip surface `#1C1C1E`
    static let surfaceElevated = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0)
    /// Tertiary pill / interactive control surface `#2C2C2E`
    static let surfaceTertiary = Color(red: 44.0 / 255.0, green: 44.0 / 255.0, blue: 46.0 / 255.0)
    /// Standardized dark square container behind every streaming provider logo `#141414`
    static let providerContainer = Color(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 20.0 / 255.0)

    // MARK: - Unified Cinema Yellow Accent & Semantic Colors
    /// Cinema Yellow `#F5C518` — single cohesive accent across the entire app
    static let cinemaYellow = Color(red: 245.0 / 255.0, green: 197.0 / 255.0, blue: 24.0 / 255.0)
    /// Warm Gold `#FFD60A` — highlights, 10-star ratings, active control tints
    static let warmGold = Color(red: 255.0 / 255.0, green: 214.0 / 255.0, blue: 10.0 / 255.0)
    /// Primary app tint
    static let accent = cinemaYellow
    /// IMDb badge fill (strictly reserved for verified IMDb scores)
    static let imdbGold = cinemaYellow

    // Semantic status colors (never used for tabs, charts, or primary CTAs)
    static let seederGreen = Color(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)
    static let amber = Color(red: 255.0 / 255.0, green: 159.0 / 255.0, blue: 10.0 / 255.0)
    static let red = Color(red: 255.0 / 255.0, green: 69.0 / 255.0, blue: 58.0 / 255.0)
    static let favorite = Color(red: 255.0 / 255.0, green: 55.0 / 255.0, blue: 95.0 / 255.0)

    // MARK: - Typography Colors
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.66)
    static let textTertiary = Color(white: 0.48)

    // MARK: - Corner Radii
    static let cardRadius: CGFloat = 16
    static let posterRadius: CGFloat = 12
    static let controlRadius: CGFloat = 10

    // MARK: - Swiss Streaming Providers
    static let coreSwissProviders: [String] = [
        "Netflix",
        "Prime Video",
        "Disney+",
        "Apple TV+",
        "blue TV",
        "HBO Max",
        "Sky/WOW",
        "Paramount+",
        "Rakuten TV"
    ]

    /// Crisp official TMDB w154 provider logo URLs used when a provider entry has no stored logo URL.
    static func defaultProviderLogoURL(for name: String) -> String? {
        let lower = name.lowercased()
        let base = "https://image.tmdb.org/t/p/w154"
        if lower.contains("netflix") { return "\(base)/pbpMk2JmcoNnQwx5JGpXngfoWtp.jpg" }
        if lower.contains("prime") || lower.contains("amazon") { return "\(base)/pvske1MyAoymrs5bguRfVqYiM9a.jpg" }
        if lower.contains("disney") { return "\(base)/97yvRBw1GzX7fXprcF80er19ot.jpg" }
        if lower.contains("apple") { return "\(base)/2E03IAZsX4ZaUqM7tXlctEPMGWS.jpg" }
        if lower.contains("blue") || lower.contains("swisscom") { return "\(base)/dB8G41Q6tSL5NBisrIeqByfepBc.jpg" }
        if lower.contains("hbo") || lower == "max" { return "\(base)/jbe4gVSfRlbPTdESXhEKpornsfu.jpg" }
        if lower.contains("sky") || lower.contains("wow") { return "\(base)/68MNrwlkpF7WnmNPXLah69CR5cb.jpg" }
        if lower.contains("paramount") { return "\(base)/h5DcR0J2EESLitnhR8xLG1QymTE.jpg" }
        if lower.contains("rakuten") { return "\(base)/bZvc9dXrXNly7cA0V4D9pR8yJwm.jpg" }
        if lower.contains("canal") { return "\(base)/eBXzkFEigLJiofK7dH1k0d3P2r.jpg" }
        if lower.contains("mubi") { return "\(base)/fj9Y8iHDONY695w6x426630s4zD.jpg" }
        if lower.contains("crunchyroll") { return "\(base)/mXeC4TrcgdU6ltE9bCBCEORwSQR.jpg" }
        return nil
    }

    static func providerFallbackBackground(for name: String) -> Color {
        let lower = name.lowercased()
        // Keep Netflix inside a dark #141414 container with crisp red "N" instead of a naked glyph or loud red block
        if lower.contains("netflix") {
            return providerContainer
        }
        if lower.contains("apple") {
            return providerContainer
        }
        if lower.contains("prime") || lower.contains("amazon") {
            return Color(red: 0.0 / 255.0, green: 120.0 / 255.0, blue: 175.0 / 255.0)
        }
        if lower.contains("disney") {
            return Color(red: 17.0 / 255.0, green: 50.0 / 255.0, blue: 145.0 / 255.0)
        }
        if lower.contains("blue") || lower.contains("swisscom") {
            return Color(red: 0.0 / 255.0, green: 76.0 / 255.0, blue: 168.0 / 255.0)
        }
        if lower.contains("hbo") || lower == "max" {
            return Color(red: 92.0 / 255.0, green: 36.0 / 255.0, blue: 196.0 / 255.0)
        }
        if lower.contains("sky") || lower.contains("wow") {
            return Color(red: 18.0 / 255.0, green: 108.0 / 255.0, blue: 90.0 / 255.0)
        }
        if lower.contains("paramount") {
            return Color(red: 0.0 / 255.0, green: 82.0 / 255.0, blue: 214.0 / 255.0)
        }
        if lower.contains("rakuten") {
            return Color(red: 191.0 / 255.0, green: 0.0 / 255.0, blue: 0.0 / 255.0)
        }
        if lower.contains("canal") {
            return providerContainer
        }
        if lower.contains("mubi") {
            return Color(red: 15.0 / 255.0, green: 38.0 / 255.0, blue: 148.0 / 255.0)
        }
        if lower.contains("crunchyroll") {
            return Color(red: 224.0 / 255.0, green: 102.0 / 255.0, blue: 20.0 / 255.0)
        }
        return providerContainer
    }

    static func providerFallbackForeground(for name: String) -> Color {
        if name.lowercased().contains("netflix") {
            return Color(red: 229.0 / 255.0, green: 9.0 / 255.0, blue: 20.0 / 255.0)
        }
        return .white
    }

    static func providerMonogram(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("netflix") { return "N" }
        if lower.contains("prime") || lower.contains("amazon") { return "PV" }
        if lower.contains("disney") { return "D+" }
        if lower.contains("apple") { return "TV" }
        if lower.contains("blue") { return "b" }
        if lower.contains("hbo") || lower == "max" { return "M" }
        if lower.contains("sky") || lower.contains("wow") { return "SK" }
        if lower.contains("paramount") { return "P+" }
        if lower.contains("rakuten") { return "R" }
        if lower.contains("canal") { return "C+" }
        if lower.contains("mubi") { return "MB" }
        if lower.contains("crunchyroll") { return "CR" }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "•" }
        return String(trimmed.prefix(2)).uppercased()
    }
}
