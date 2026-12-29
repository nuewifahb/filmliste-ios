import SwiftUI

// MARK: - iOS 26 Liquid Glass Container Wrapper
/// Groups nearby floating Liquid Glass controls so iOS 26 blends and renders them together.
struct GlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: Content

    init(spacing: CGFloat = 10, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
    }
}

// MARK: - Liquid Glass View Helpers (Controls & Floating Navigation Only)
extension View {
    @ViewBuilder
    func applyTabBarMinimizeOnScroll() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }

    @ViewBuilder
    func floatingGlassCapsule(isSelected: Bool = false, interactive: Bool = true) -> some View {
        if isSelected {
            self.background(AppTheme.accent, in: Capsule(style: .continuous))
        } else if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule(style: .continuous))
        }
    }

    @ViewBuilder
    func floatingGlassCircle(interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: .circle)
        } else {
            self.background(.ultraThinMaterial, in: Circle())
        }
    }

    /// High-contrast dark Liquid Glass circle designed specifically for floating buttons over bright/busy poster artwork.
    @ViewBuilder
    func posterOverlayClearGlassCircle(backingOpacity: Double = 0.62) -> some View {
        if #available(iOS 26.0, *) {
            self
                .background(Color.black.opacity(backingOpacity), in: Circle())
                .glassEffect(.clear.interactive(), in: .circle)
                .shadow(color: Color.black.opacity(0.32), radius: 6, y: 2)
        } else {
            self
                .background(Color.black.opacity(backingOpacity), in: Circle())
                .background(.ultraThinMaterial.opacity(0.5), in: Circle())
                .shadow(color: Color.black.opacity(0.32), radius: 6, y: 2)
        }
    }

    @ViewBuilder
    func applyZoomTransition(sourceID: String?, in namespace: Namespace.ID?) -> some View {
        if let sourceID, let namespace {
            self.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }
}

// MARK: - Responsive Horizontal Wrapping Layout (Prevents Chip Truncation)
struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat = 8
    var verticalSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var measuredMaxWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            measuredMaxWidth = max(measuredMaxWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        let resolvedWidth = proposal.width ?? measuredMaxWidth
        return CGSize(width: resolvedWidth, height: currentY + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX: CGFloat = bounds.minX
        var currentY: CGFloat = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
