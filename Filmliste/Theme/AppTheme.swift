import SwiftUI

enum AppTheme {
    // MARK: - Core OLED Dark Surfaces
    /// Pure OLED black `#000000`
    static let background = Color(red: 0.0, green: 0.0, blue: 0.0)
    /// Primary elevated card surface `#141416`
    static let surface = Color(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 22.0 / 255.0)
    /// Secondary elevated control / chip surface `#1C1C1E`
    static let surfaceElevated = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0)
    /// Tertiary pill / interactive control surface `#2C2C2E`
    static let surfaceTertiary = Color(red: 44.0 / 255.0, green: 44.0 / 255.0, blue: 46.0 / 255.0)

    // MARK: - Brand & Semantic Colors
    /// Official IMDb amber/gold `#F5C518`
    static let imdbGold = Color(red: 245.0 / 255.0, green: 197.0 / 255.0, blue: 24.0 / 255.0)
    /// Clean iOS green accent (`AccentColor` `#30D158`)
    static let accent = Color.accentColor
    static let green = Color(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)
    static let amber = Color(red: 255.0 / 255.0, green: 159.0 / 255.0, blue: 10.0 / 255.0)
    static let red = Color(red: 255.0 / 255.0, green: 69.0 / 255.0, blue: 58.0 / 255.0)
    static let favorite = Color(red: 255.0 / 255.0, green: 55.0 / 255.0, blue: 95.0 / 255.0)

    // MARK: - Typography Colors
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.64)
    static let textTertiary = Color(white: 0.44)

    // MARK: - Corner Radii
    static let cardRadius: CGFloat = 14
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
        "Paramount+"
    ]

    static func providerColor(for name: String) -> Color {
        let lower = name.lowercased()
        if lower.contains("netflix") {
            return Color(red: 229.0 / 255.0, green: 9.0 / 255.0, blue: 20.0 / 255.0)
        } else if lower.contains("prime") || lower.contains("amazon") {
            return Color(red: 0.0 / 255.0, green: 168.0 / 255.0, blue: 225.0 / 255.0)
        } else if lower.contains("disney") {
            return Color(red: 17.0 / 255.0, green: 60.0 / 255.0, blue: 207.0 / 255.0)
        } else if lower.contains("apple") {
            return Color(red: 62.0 / 255.0, green: 62.0 / 255.0, blue: 66.0 / 255.0)
        } else if lower.contains("blue") || lower.contains("swisscom") {
            return Color(red: 0.0 / 255.0, green: 87.0 / 255.0, blue: 184.0 / 255.0)
        } else if lower.contains("hbo") || lower == "max" {
            return Color(red: 116.0 / 255.0, green: 46.0 / 255.0, blue: 235.0 / 255.0)
        } else if lower.contains("sky") || lower.contains("wow") {
            return Color(red: 14.0 / 255.0, green: 158.0 / 255.0, blue: 120.0 / 255.0)
        } else if lower.contains("paramount") {
            return Color(red: 0.0 / 255.0, green: 100.0 / 255.0, blue: 255.0 / 255.0)
        } else if lower.contains("canal") {
            return Color(red: 36.0 / 255.0, green: 36.0 / 255.0, blue: 40.0 / 255.0)
        } else if lower.contains("mubi") {
            return Color(red: 15.0 / 255.0, green: 38.0 / 255.0, blue: 148.0 / 255.0)
        } else if lower.contains("crunchyroll") {
            return Color(red: 244.0 / 255.0, green: 117.0 / 255.0, blue: 33.0 / 255.0)
        } else if lower.contains("play suisse") || lower.contains("srf") {
            return Color(red: 196.0 / 255.0, green: 22.0 / 255.0, blue: 28.0 / 255.0)
        } else if lower.contains("youtube") || lower.contains("google") {
            return Color(red: 204.0 / 255.0, green: 24.0 / 255.0, blue: 30.0 / 255.0)
        }
        return surfaceTertiary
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
        if lower.contains("canal") { return "C+" }
        if lower.contains("mubi") { return "MB" }
        if lower.contains("crunchyroll") { return "CR" }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "•" }
        return String(trimmed.prefix(2)).uppercased()
    }
}
