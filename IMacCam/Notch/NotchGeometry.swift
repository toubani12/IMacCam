import CoreGraphics

/// The clickable "notch" area of one screen.
///
/// All rects and points are in global screen coordinates (origin at the bottom-left of
/// the primary display), the same space `NSEvent.mouseLocation` and `NSScreen.frame` use.
struct NotchGeometry: Equatable, Sendable {
    /// Region used on displays without a camera housing (external monitors, older Macs).
    static let fallbackWidth: CGFloat = 180
    static let fallbackHeight: CGFloat = 24
    /// A little tolerance on each side of the physical notch.
    static let horizontalSlop: CGFloat = 6

    let hitRect: CGRect
    let hasHardwareNotch: Bool

    /// - Parameters:
    ///   - screenFrame: `NSScreen.frame`.
    ///   - topInset: `NSScreen.safeAreaInsets.top` (non-zero only on notched displays).
    ///   - leftAuxWidth: width of `NSScreen.auxiliaryTopLeftArea`, if any.
    ///   - rightAuxWidth: width of `NSScreen.auxiliaryTopRightArea`, if any.
    ///   - menuBarHeight: height of the menu bar on that screen, 0 when hidden.
    init(
        screenFrame: CGRect,
        topInset: CGFloat,
        leftAuxWidth: CGFloat?,
        rightAuxWidth: CGFloat?,
        menuBarHeight: CGFloat
    ) {
        if topInset > 0,
           let left = leftAuxWidth,
           let right = rightAuxWidth,
           left > 0, right > 0,
           left + right < screenFrame.width {
            let minX = screenFrame.minX + left - Self.horizontalSlop
            let maxX = screenFrame.maxX - right + Self.horizontalSlop
            hitRect = CGRect(x: minX, y: screenFrame.maxY - topInset, width: maxX - minX, height: topInset)
            hasHardwareNotch = true
        } else {
            let height = menuBarHeight > 0 ? menuBarHeight : Self.fallbackHeight
            hitRect = CGRect(
                x: screenFrame.midX - Self.fallbackWidth / 2,
                y: screenFrame.maxY - height,
                width: Self.fallbackWidth,
                height: height
            )
            hasHardwareNotch = false
        }
    }

    /// Inclusive on every edge, because a cursor pushed against the top of the
    /// screen reports `y == screenFrame.maxY`.
    func contains(_ point: CGPoint) -> Bool {
        point.x >= hitRect.minX && point.x <= hitRect.maxX
            && point.y >= hitRect.minY && point.y <= hitRect.maxY
    }
}
