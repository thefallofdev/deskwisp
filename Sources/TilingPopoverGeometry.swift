import Foundation

// The status-item popover has one stable viewport per opening. AppKit receives
// its final size before positioning it; later SwiftUI rows scroll inside it.
enum TilingPopoverGeometry {
    static let maximumSize = CGSize(width: 340, height: 640)
    static let screenMargin: CGFloat = 8
    static let verticalChrome: CGFloat = 24

    static func screenIndex(containing anchor: CGRect, in frames: [CGRect]) -> Int? {
        let x = anchor.origin.x + anchor.size.width / 2
        let y = anchor.origin.y + anchor.size.height / 2
        guard x.isFinite, y.isFinite else { return nil }
        return frames.firstIndex { frame in
            frame.size.width > 0 && frame.size.height > 0 &&
            x >= frame.origin.x && x < frame.origin.x + frame.size.width &&
            y >= frame.origin.y && y < frame.origin.y + frame.size.height
        }
    }

    /// Centred under the icon, moved only as far as the display's edges require.
    static func origin(size: CGSize, below anchor: CGRect, in visibleFrame: CGRect) -> CGPoint {
        let low = visibleFrame.minX + screenMargin, high = max(low, visibleFrame.maxX - screenMargin - size.width)
        return CGPoint(x: min(high, max(low, anchor.midX - size.width / 2)), y: min(anchor.minY, visibleFrame.maxY) - 6 - size.height)
    }

    static func contentSize(fitting desired: CGSize, below anchor: CGRect, in visibleFrame: CGRect) -> CGSize {
        let visibleTop = visibleFrame.origin.y + visibleFrame.size.height
        guard visibleFrame.size.width.isFinite, visibleFrame.size.height.isFinite,
              visibleFrame.origin.y.isFinite, visibleTop.isFinite,
              visibleFrame.size.width > 0, visibleFrame.size.height > 0 else { return maximumSize }
        let width = desired.width.isFinite && desired.width > 0 ? desired.width : maximumSize.width
        let height = desired.height.isFinite && desired.height > 0 ? desired.height : maximumSize.height
        let anchorBottom = min(anchor.origin.y, anchor.origin.y + anchor.size.height)
        let top = anchorBottom.isFinite ? min(anchorBottom, visibleTop) : visibleTop
        let availableWidth = max(1, visibleFrame.size.width - screenMargin * 2)
        let availableHeight = max(1, top - visibleFrame.origin.y - verticalChrome - screenMargin)
        return CGSize(width: min(ceil(width), maximumSize.width, availableWidth),
                      height: min(ceil(height), maximumSize.height, availableHeight))
    }
}
