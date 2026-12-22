import CoreGraphics

/// Places the drag card beside System Settings without covering its list.
/// Every rectangle uses AppKit coordinates.
enum PermissionGuideGeometry {
    enum Side: Equatable { case below, right, left, inside }
    struct Placement: Equatable { var frame: CGRect; var side: Side }

    static let gap: CGFloat = 10
    static let sidebar: CGFloat = 225

    /// Core Graphics measures down from the top of the primary display.
    static func appKitFrame(_ frame: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    static func placement(card: CGSize, settings: CGRect, visible: CGRect) -> Placement {
        let pane = listArea(settings)
        let x = clamp(pane.midX - card.width / 2, visible.minX + gap, visible.maxX - card.width - gap)
        let y = clamp(pane.midY - card.height / 2, visible.minY + gap, visible.maxY - card.height - gap)
        let below = settings.minY - gap - card.height
        if below >= visible.minY { return .init(frame: CGRect(origin: CGPoint(x: x, y: below), size: card), side: .below) }
        let right = settings.maxX + gap
        if right + card.width <= visible.maxX { return .init(frame: CGRect(origin: CGPoint(x: right, y: y), size: card), side: .right) }
        let left = settings.minX - gap - card.width
        if left >= visible.minX { return .init(frame: CGRect(origin: CGPoint(x: left, y: y), size: card), side: .left) }
        let inside = clamp(settings.minY + gap, visible.minY + gap, visible.maxY - card.height - gap)
        return .init(frame: CGRect(origin: CGPoint(x: x, y: inside), size: card), side: .inside)
    }

    /// The part of System Settings to the right of its sidebar.
    static func listArea(_ settings: CGRect) -> CGRect {
        let inset = min(sidebar, settings.width / 3)
        return CGRect(x: settings.minX + inset, y: settings.minY, width: settings.width - inset, height: settings.height)
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { max(low, min(value, max(low, high))) }
}
