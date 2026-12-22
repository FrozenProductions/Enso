import Foundation

enum WheelPosition: String {
    case center, cursor

    func center(screen: CGRect, pointer: CGPoint, diameter: CGFloat) -> CGPoint {
        guard self == .cursor else { return CGPoint(x: screen.midX, y: screen.midY) }
        let radius = min(diameter, screen.width, screen.height) / 2
        return CGPoint(
            x: min(max(pointer.x, screen.minX + radius), screen.maxX - radius),
            y: min(max(pointer.y, screen.minY + radius), screen.maxY - radius))
    }
}

enum WheelMetrics {
    static let iconRadius: CGFloat = 124
    static let diameter: CGFloat = 368
    static let innerRadius: CGFloat = 68
    static let panelInset: CGFloat = 40
    static let sizes = 280.0...480.0

    static func panelSide(for size: CGFloat) -> CGFloat {
        size + 2 * panelInset
    }
}

/// Shared layout and hit testing for the ring. Coordinates start at the top left,
/// with angles increasing clockwise from the top.
enum WheelGeometry {
    /// AppKit window points start at the bottom left. Wheel offsets start at the center, with y down.
    static func offset(fromWindowPoint point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: point.x - size.width / 2, y: size.height / 2 - point.y)
    }

    static func point(center: CGPoint, angle: Double, radius: CGFloat) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: center.x + sin(radians) * radius, y: center.y - cos(radians) * radius)
    }

    static func iconCenter(angle: Double, size: CGFloat = WheelMetrics.diameter) -> CGPoint {
        let center = CGPoint(x: size / 2, y: size / 2)
        return point(center: center, angle: angle, radius: WheelMetrics.iconRadius * size / WheelMetrics.diameter)
    }

    static func ringRadii(for size: CGFloat) -> ClosedRange<CGFloat> {
        (WheelMetrics.innerRadius * size / WheelMetrics.diameter)...(size / 2)
    }

    static func contains(distance: CGFloat, size: CGFloat) -> Bool {
        ringRadii(for: size).contains(distance)
    }
}

/// Replaced as a unit whenever navigation assigns a screen.
struct WheelLayout {
    let screen: WheelScreen
    let sectors: [WheelSlice]
    let controls: [WheelOption]

    init(_ screen: WheelScreen) {
        self.screen = screen
        sectors = screen.sectors
        controls = sectors.compactMap { screen.isEnabled($0.option) ? $0.option : nil }
    }

    /// Drag tracking also needs disabled arrows, which hover and clicks ignore.
    func slice(at offset: CGPoint, size: CGFloat, includeDisabled: Bool = false) -> WheelSlice? {
        guard WheelGeometry.contains(distance: hypot(offset.x, offset.y), size: size) else { return nil }
        let angle = atan2(offset.x, -offset.y) * 180 / .pi
        guard let slice = sectors.first(where: { $0.contains(angle) }),
              includeDisabled || screen.isEnabled(slice.option) else { return nil }
        return slice
    }
}
