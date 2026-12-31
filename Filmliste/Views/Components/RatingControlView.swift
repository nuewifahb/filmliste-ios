import SwiftUI
import UIKit

/// Silky 120fps, zero-lag 10-star Cinema Yellow rating control supporting 0.5-star increments (0.5...10.0).
/// Uses iOS 18+ `UIGestureRecognizerRepresentable` (`UIPanGestureRecognizer` + `UITapGestureRecognizer`)
/// so vertical scroll gestures pass directly to `ScrollView` with zero hitching while horizontal scrubbing locks cleanly.
struct StarRatingView: View {
    let committedRating: Double?
    let onCommit: (Double?) -> Void

    @State private var displayRating: Double?
    @State private var starRowWidth: CGFloat = 0
    @State private var isScrubbing: Bool = false
    @State private var lastHalfStep: Int? = nil

    init(committedRating: Double?, onCommit: @escaping (Double?) -> Void) {
        self.committedRating = committedRating
        self.onCommit = onCommit
        self._displayRating = State(initialValue: committedRating)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header Row: Title + Live Numeric Readout + Compact Step/Clear Controls
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.myRating)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)

                    if let current = displayRating {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(RatingFormatter.value(current))
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.warmGold)
                            Text("/ 10")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                        .lineLimit(1)
                    } else {
                        Text(L10n.notRated)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(AppTheme.textTertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Button {
                        stepBy(-0.5)
                    } label: {
                        Text("−0.5")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(canStepDown ? AppTheme.textPrimary : AppTheme.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6.5)
                            .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canStepDown)

                    Button {
                        stepBy(0.5)
                    } label: {
                        Text("+0.5")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(canStepUp ? AppTheme.textPrimary : AppTheme.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6.5)
                            .background(AppTheme.surfaceElevated, in: Capsule(style: .continuous))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canStepUp)

                    if displayRating != nil {
                        Button {
                            Haptics.selection()
                            displayRating = nil
                            if committedRating != nil {
                                onCommit(nil)
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(AppTheme.textSecondary)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.reset)
                    }
                }
            }

            // Lightweight 10-Star Vector Row
            let iconPointSize = resolvedIconSize(for: starRowWidth)

            HStack(spacing: 4) {
                ForEach(1...10, id: \.self) { starIndex in
                    Image(systemName: starSymbol(for: starIndex))
                        .font(.system(size: iconPointSize, weight: .semibold))
                        .foregroundStyle(starColor(for: starIndex))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
            }
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                if abs(newWidth - starRowWidth) > 0.5 {
                    starRowWidth = newWidth
                }
            }
            .gesture(
                StarHorizontalPanGesture(
                    starRowWidth: starRowWidth,
                    onScrubBegan: { localX, fallbackWidth in
                        let width = starRowWidth > 1 ? starRowWidth : fallbackWidth
                        guard let candidate = Self.quantizedRating(for: localX, width: width) else { return }
                        isScrubbing = true
                        let halfStep = Int((candidate * 2.0).rounded())
                        let previousStep = displayRating.map { Int(($0 * 2.0).rounded()) }
                        lastHalfStep = halfStep
                        if halfStep != previousStep {
                            applyDisplayRatingWithoutAnimation(candidate)
                            Haptics.selection()
                        }
                    },
                    onScrubChanged: { localX, fallbackWidth in
                        let width = starRowWidth > 1 ? starRowWidth : fallbackWidth
                        guard let candidate = Self.quantizedRating(for: localX, width: width) else { return }
                        let halfStep = Int((candidate * 2.0).rounded())
                        guard halfStep != lastHalfStep else { return }
                        lastHalfStep = halfStep
                        applyDisplayRatingWithoutAnimation(candidate)
                        Haptics.selection()
                    },
                    onScrubEnded: {
                        let finalValue = displayRating
                        isScrubbing = false
                        lastHalfStep = nil
                        commitIfChanged(finalValue)
                    }
                )
            )
            .gesture(
                StarTapGesture(
                    starRowWidth: starRowWidth,
                    onTapLocation: { localX, fallbackWidth in
                        let width = starRowWidth > 1 ? starRowWidth : fallbackWidth
                        guard let tapped = Self.quantizedRating(for: localX, width: width) else { return }
                        applyDisplayRatingWithoutAnimation(tapped)
                        Haptics.selection()
                        commitIfChanged(tapped)
                    }
                )
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.ratingSliderA11y)
            .accessibilityValue(displayRating.map { RatingFormatter.spacedOutOfTen($0) } ?? L10n.notRated)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: stepBy(0.5)
                case .decrement: stepBy(-0.5)
                @unknown default: break
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
        .onChange(of: committedRating) { _, newValue in
            if !isScrubbing {
                displayRating = newValue
            }
        }
    }

    private var canStepDown: Bool {
        guard let displayRating else { return true }
        return displayRating > RatingFormatter.range.lowerBound
    }

    private var canStepUp: Bool {
        guard let displayRating else { return true }
        return displayRating < RatingFormatter.range.upperBound
    }

    private func resolvedIconSize(for width: CGFloat) -> CGFloat {
        guard width > 1 else { return 21 }
        let slotWidth = (width - 36.0) / 10.0
        return min(24.0, max(13.0, slotWidth * 0.80))
    }

    private func starSymbol(for index: Int) -> String {
        guard let current = displayRating else { return "star" }
        let threshold = Double(index)
        if current >= threshold - 0.01 {
            return "star.fill"
        } else if current >= threshold - 0.51 {
            return "star.leadinghalf.filled"
        } else {
            return "star"
        }
    }

    private func starColor(for index: Int) -> Color {
        guard let current = displayRating else { return AppTheme.textTertiary.opacity(0.55) }
        return current >= Double(index) - 0.51
            ? AppTheme.warmGold
            : AppTheme.textTertiary.opacity(0.50)
    }

    private func applyDisplayRatingWithoutAnimation(_ value: Double?) {
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            displayRating = value
        }
    }

    private func commitIfChanged(_ finalValue: Double?) {
        switch (finalValue, committedRating) {
        case (.none, .none):
            return
        case let (lhs?, rhs?) where abs(lhs - rhs) < 0.001:
            return
        default:
            onCommit(finalValue)
        }
    }

    /// Pure O(1) mapping from horizontal touch x-coordinate to 0.5...10.0 rating in 0.5 steps.
    /// Returns `nil` when `width <= 1` so `5.0` is NEVER fabricated before layout finishes.
    static func quantizedRating(for x: CGFloat, width: CGFloat) -> Double? {
        guard width > 1 else { return nil }
        let clampedX = min(max(0, x), width)
        let rawStep = Int(((clampedX / width) * 20.0).rounded(.up))
        let clampedStep = min(20, max(1, rawStep))
        return Double(clampedStep) * 0.5
    }

    private func stepBy(_ delta: Double) {
        let base = displayRating ?? (delta > 0 ? 6.5 : 7.5)
        let target = RatingFormatter.snap(base + delta)
        guard displayRating == nil || abs((displayRating ?? 0) - target) > 0.001 else { return }
        Haptics.selection()
        displayRating = target
        commitIfChanged(target)
    }
}

// MARK: - iOS 18+ UIKit Horizontal Scrubbing Pan Gesture Bridge
/// Immediately fails on vertical pans (`abs(velocity.x) <= abs(velocity.y)`) so `ScrollView` scrolls natively without delay.
private struct StarHorizontalPanGesture: UIGestureRecognizerRepresentable {
    let starRowWidth: CGFloat
    let onScrubBegan: (CGFloat, CGFloat) -> Void
    let onScrubChanged: (CGFloat, CGFloat) -> Void
    let onScrubEnded: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let localX = context.converter.localLocation.x
        let fallbackWidth = recognizer.view?.bounds.width ?? 0

        switch recognizer.state {
        case .began:
            onScrubBegan(localX, fallbackWidth)
        case .changed:
            onScrubChanged(localX, fallbackWidth)
        case .ended, .cancelled, .failed:
            onScrubEnded()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

// MARK: - iOS 18+ UIKit Single-Tap Gesture Bridge
private struct StarTapGesture: UIGestureRecognizerRepresentable {
    let starRowWidth: CGFloat
    let onTapLocation: (CGFloat, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer()
        recognizer.numberOfTapsRequired = 1
        recognizer.numberOfTouchesRequired = 1
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UITapGestureRecognizer, context: Context) {}

    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        guard recognizer.state == .ended else { return }
        let localX = context.converter.localLocation.x
        let fallbackWidth = recognizer.view?.bounds.width ?? 0
        onTapLocation(localX, fallbackWidth)
    }
}

/// Backward-compatible alias for any callers referencing the previous name.
typealias RatingControlView = StarRatingView
