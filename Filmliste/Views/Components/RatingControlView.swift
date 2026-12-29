import SwiftUI

/// Tactile, proportional 10-star Cinema Yellow rating control supporting 0.5-star increments (0.5...10.0).
/// Uses tap-to-rate (left half = .5, right half = full) and horizontal-dominant scrubbing so vertical scrolling never mutates a rating.
struct RatingControlView: View {
    @Binding var rating: Double?
    var onChanged: ((Double?) -> Void)? = nil

    @State private var feedbackTick = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header Row: Title + Live Numeric Readout + Compact Controls
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.myRating)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)

                    if let current = rating {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(RatingFormatter.value(current))
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.warmGold)
                                .contentTransition(.numericText())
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

                    if rating != nil {
                        Button {
                            feedbackTick += 1
                            withAnimation(.snappy(duration: 0.18)) {
                                updateRating(nil)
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

            // Proportional Single-Row 10-Star Selector (fits 375pt iPhone effortlessly)
            GeometryReader { proxy in
                let totalWidth = max(1, proxy.size.width)
                let spacing: CGFloat = 4
                let slotWidth = max(18, (totalWidth - spacing * 9.0) / 10.0)
                let iconSize = min(24.0, max(16.0, slotWidth * 0.80))

                HStack(spacing: spacing) {
                    ForEach(1...10, id: \.self) { starIndex in
                        Image(systemName: starSymbol(for: starIndex))
                            .font(.system(size: iconSize, weight: .semibold))
                            .foregroundStyle(starColor(for: starIndex))
                            .frame(width: slotWidth, height: 34)
                            .scaleEffect(isHighlightedStar(starIndex) ? 1.05 : 1.0)
                            .contentShape(Rectangle())
                    }
                }
                .frame(width: totalWidth, height: 36, alignment: .center)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { location in
                    let tapped = ratingForX(location.x, totalWidth: totalWidth)
                    applySnapped(tapped)
                }
                .gesture(
                    // Require horizontal dominance so vertical ScrollView drags never accidentally mutate a rating
                    DragGesture(minimumDistance: 12, coordinateSpace: .local)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.1 else {
                                return
                            }
                            let scrubbed = ratingForX(value.location.x, totalWidth: totalWidth)
                            applySnapped(scrubbed)
                        }
                )
            }
            .frame(height: 36)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.ratingSliderA11y)
            .accessibilityValue(rating.map { RatingFormatter.spacedOutOfTen($0) } ?? L10n.notRated)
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
        .sensoryFeedback(.selection, trigger: feedbackTick)
    }

    private var canStepDown: Bool {
        guard let rating else { return true }
        return rating > RatingFormatter.range.lowerBound
    }

    private var canStepUp: Bool {
        guard let rating else { return true }
        return rating < RatingFormatter.range.upperBound
    }

    private func starSymbol(for index: Int) -> String {
        guard let current = rating else { return "star" }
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
        guard let current = rating else { return AppTheme.textTertiary.opacity(0.55) }
        return current >= Double(index) - 0.51
            ? AppTheme.warmGold
            : AppTheme.textTertiary.opacity(0.50)
    }

    private func isHighlightedStar(_ index: Int) -> Bool {
        guard let current = rating else { return false }
        return abs(current.rounded(.up) - Double(index)) < 0.01
    }

    private func ratingForX(_ x: CGFloat, totalWidth: CGFloat) -> Double {
        let clamped = min(max(0, x), totalWidth - 0.01)
        let fraction = clamped / totalWidth
        let rawHalfSteps = Int(floor(fraction * 20.0)) + 1 // 1...20
        let value = Double(min(20, max(1, rawHalfSteps))) * 0.5
        return RatingFormatter.snap(value)
    }

    private func stepBy(_ delta: Double) {
        let base = rating ?? (delta > 0 ? 6.5 : 7.5)
        let target = RatingFormatter.snap(base + delta)
        applySnapped(target)
    }

    private func applySnapped(_ newValue: Double) {
        let snapped = RatingFormatter.snap(newValue)
        if rating == nil || abs((rating ?? 0) - snapped) > 0.001 {
            feedbackTick += 1
            withAnimation(.snappy(duration: 0.14)) {
                updateRating(snapped)
            }
        }
    }

    private func updateRating(_ value: Double?) {
        rating = value
        onChanged?(value)
    }
}
