import CoreGraphics
import Foundation

enum PopupLayout {
    static let defaultSize = CGSize(
        width: AppMetrics.islandWidth,
        height: AppMetrics.islandHeight
    )
    static let defaultTopInset: CGFloat = 12

    static func frame(
        inVisibleFrame visibleFrame: CGRect,
        size: CGSize = defaultSize,
        topInset: CGFloat = defaultTopInset
    ) -> CGRect {
        let width = min(size.width, visibleFrame.width)
        let height = min(size.height, visibleFrame.height)
        let x = visibleFrame.midX - width / 2
        let y = visibleFrame.maxY - height - max(0, topInset)

        return CGRect(
            x: max(visibleFrame.minX, x),
            y: max(visibleFrame.minY, y),
            width: width,
            height: height
        )
    }
}
