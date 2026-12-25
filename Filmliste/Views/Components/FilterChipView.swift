import SwiftUI

struct FilterChipView: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.light()
            action()
        }) {
            Text(title)
                .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.white : CinemaTheme.textSecondary)
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isSelected
                                ? Color.white.opacity(0.16)
                                : Color.white.opacity(0.045)
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(
                            isSelected
                                ? Color.white.opacity(0.55)
                                : CinemaTheme.borderSubtle,
                            lineWidth: isSelected ? 1.1 : 1.0
                        )
                )
        }
        .buttonStyle(.plain)
    }
}
