import Foundation

/// Unified 0.5 – 10.0 rating scale in 0.5 steps.
enum RatingFormatter {
    static let range: ClosedRange<Double> = 0.5...10.0
    static let step: Double = 0.5

    /// Clamp to 0.5...10.0 and snap to the nearest 0.5 step.
    static func snap(_ value: Double) -> Double {
        let snapped = (value * 2).rounded() / 2
        return min(range.upperBound, max(range.lowerBound, snapped))
    }

    /// "8" or "6.5" (never "8.0")
    static func value(_ rating: Double) -> String {
        let snapped = (rating * 2).rounded() / 2
        if snapped == snapped.rounded() {
            return String(Int(snapped))
        }
        return String(format: "%.1f", snapped)
    }

    /// "8/10" or "6.5/10"
    static func outOfTen(_ rating: Double) -> String {
        "\(value(rating))/10"
    }

    /// "8.5 / 10"
    static func spacedOutOfTen(_ rating: Double) -> String {
        "\(value(rating)) / 10"
    }

    /// IMDb & TMDB style: always one decimal ("7.0", "8.3")
    static func imdb(_ rating: Double) -> String {
        String(format: "%.1f", rating)
    }

    /// Average with one decimal ("7.4")
    static func average(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
