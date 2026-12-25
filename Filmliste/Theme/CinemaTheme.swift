import SwiftUI

enum CinemaTheme {
    // MARK: - Core Surfaces (Warm Obsidian Palette matching screenshots)
    static let backgroundBase = Color(red: 0.051, green: 0.043, blue: 0.035)      // #0D0B09
    static let backgroundElevated = Color(red: 0.094, green: 0.078, blue: 0.063)  // #181410
    static let cardSurface = Color(red: 0.110, green: 0.096, blue: 0.082)         // #1C1815
    static let cardSurfaceSecondary = Color(red: 0.094, green: 0.082, blue: 0.071)// #181512
    static let inputSurface = Color(red: 0.129, green: 0.114, blue: 0.098)        // #211D19

    // MARK: - Accents
    static let gold = Color(red: 0.961, green: 0.725, blue: 0.259)                // #F5B942
    static let warmBronze = Color(red: 0.788, green: 0.659, blue: 0.459)          // #C9A875
    static let toggleGold = Color(red: 0.808, green: 0.682, blue: 0.478)          // #CEAE7A
    static let ctaTop = Color(red: 0.235, green: 0.208, blue: 0.176)              // #3C352D
    static let ctaBottom = Color(red: 0.173, green: 0.153, blue: 0.129)           // #2C2721

    // MARK: - Text Hierarchy
    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.635, green: 0.600, blue: 0.565)       // #A29990
    static let textMuted = Color(red: 0.475, green: 0.443, blue: 0.412)           // #797169

    // MARK: - Strokes
    static let borderSubtle = Color.white.opacity(0.09)
    static let borderMedium = Color.white.opacity(0.16)
    static let borderHighlight = Color(red: 0.788, green: 0.659, blue: 0.459).opacity(0.52)

    // MARK: - Ambient Background View
    @ViewBuilder
    static var ambientBackground: some View {
        ZStack {
            backgroundBase.ignoresSafeArea()
            RadialGradient(
                colors: [
                    Color(red: 0.21, green: 0.15, blue: 0.09).opacity(0.42),
                    Color(red: 0.11, green: 0.08, blue: 0.05).opacity(0.18),
                    Color.clear
                ],
                center: UnitPoint(x: 0.72, y: 0.14),
                startRadius: 20,
                endRadius: 430
            )
            .ignoresSafeArea()
        }
    }
}

// MARK: - Reusable Card ViewModifier
struct CinemaCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var highlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(CinemaTheme.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlighted ? CinemaTheme.borderHighlight : CinemaTheme.borderSubtle,
                        lineWidth: highlighted ? 1.2 : 1.0
                    )
            )
    }
}

extension View {
    func cinemaCard(cornerRadius: CGFloat = 16, highlighted: Bool = false) -> some View {
        modifier(CinemaCardModifier(cornerRadius: cornerRadius, highlighted: highlighted))
    }
}
