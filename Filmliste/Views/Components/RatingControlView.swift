import SwiftUI

struct RatingControlView: View {
    @Binding var rating: Double?
    var onChanged: ((Double?) -> Void)? = nil

    private let steps: [Double] = stride(
        from: RatingFormatter.range.lowerBound,
        through: RatingFormatter.range.upperBound,
        by: RatingFormatter.step
    ).map { ($0 * 2).rounded() / 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top Row: Label + Live Readout + Reset
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Meine Bewertung")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textSecondary)

                    if let current = rating {
                        HStack(spacing: 6) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(AppTheme.accent)
                            Text(RatingFormatter.spacedOutOfTen(current))
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.textPrimary)
                                .contentTransition(.numericText())
                        }
                    } else {
                        Text("Nicht bewertet")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundStyle(AppTheme.textTertiary)
                    }
                }

                Spacer(minLength: 12)

                if rating != nil {
                    Button {
                        Haptics.light()
                        withAnimation(.snappy(duration: 0.2)) {
                            updateRating(nil)
                        }
                    } label: {
                        Text("Zurücksetzen")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                AppTheme.surfaceElevated,
                                in: Capsule(style: .continuous)
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Interactive 19-Segment (1.0 ... 10.0 in 0.5 steps) Swipe & Tap Bar
            GeometryReader { proxy in
                let totalWidth = max(1, proxy.size.width)
                let spacing: CGFloat = 3
                let count = steps.count
                let barWidth = max(4, (totalWidth - CGFloat(count - 1) * spacing) / CGFloat(count))

                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, value in
                        let isFilled = (rating ?? 0) >= value - 0.01
                        let isExact = rating != nil && abs((rating ?? 0) - value) < 0.01
                        let heightFraction = 0.45 + 0.55 * (Double(index) / Double(max(1, count - 1)))

                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .fill(segmentColor(isFilled: isFilled, isExact: isExact))
                            .frame(width: barWidth, height: 34 * heightFraction)
                            .frame(height: 36, alignment: .bottom)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                applySnapped(value)
                            }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let clampedX = min(max(0, gesture.location.x), totalWidth - 0.01)
                            let fraction = clampedX / totalWidth
                            let index = min(count - 1, max(0, Int(fraction * CGFloat(count))))
                            applySnapped(steps[index])
                        }
                )
            }
            .frame(height: 38)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Bewertungsregler")
            .accessibilityValue(rating.map { RatingFormatter.spacedOutOfTen($0) } ?? "Nicht bewertet")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    stepBy(0.5)
                case .decrement:
                    stepBy(-0.5)
                @unknown default:
                    break
                }
            }

            // Scale Labels & Fine-Tune +/- 0.5 Buttons
            HStack(spacing: 10) {
                HStack(spacing: 12) {
                    Text("1")
                    Text("5")
                    Text("10")
                }
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textTertiary)

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        stepBy(-0.5)
                    } label: {
                        Text("−0.5")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(canStepDown ? AppTheme.textPrimary : AppTheme.textTertiary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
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
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                AppTheme.surfaceElevated,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canStepUp)
                }
            }
        }
        .padding(16)
        .background(
            AppTheme.surface,
            in: RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
        )
    }

    private var canStepDown: Bool {
        guard let rating else { return true }
        return rating > RatingFormatter.range.lowerBound
    }

    private var canStepUp: Bool {
        guard let rating else { return true }
        return rating < RatingFormatter.range.upperBound
    }

    private func segmentColor(isFilled: Bool, isExact: Bool) -> Color {
        if isExact {
            return AppTheme.accent
        } else if isFilled {
            return AppTheme.accent.opacity(0.82)
        } else {
            return AppTheme.surfaceTertiary
        }
    }

    private func stepBy(_ delta: Double) {
        let base = rating ?? (delta > 0 ? 6.5 : 7.5)
        let target = RatingFormatter.snap(base + delta)
        applySnapped(target)
    }

    private func applySnapped(_ newValue: Double) {
        let snapped = RatingFormatter.snap(newValue)
        if rating == nil || abs((rating ?? 0) - snapped) > 0.001 {
            Haptics.selection()
            withAnimation(.snappy(duration: 0.16)) {
                updateRating(snapped)
            }
        }
    }

    private func updateRating(_ value: Double?) {
        rating = value
        onChanged?(value)
    }
}
