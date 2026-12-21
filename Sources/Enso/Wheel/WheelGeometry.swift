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

/// Shared layout and hit testing for the ring. Coordinates start at the top left,
/// with angles increasing clockwise from the top.
enum WheelGeometry {
    static let iconRadius: CGFloat = 124
    static let diameter: CGFloat = 368
    static let innerRadius: CGFloat = 68

    static func point(center: CGPoint, angle: Double, radius: CGFloat) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: center.x + sin(radians) * radius, y: center.y - cos(radians) * radius)
    }

    static func iconCenter(angle: Double, size: CGFloat = diameter) -> CGPoint {
        let center = CGPoint(x: size / 2, y: size / 2)
        return point(center: center, angle: angle, radius: iconRadius * size / diameter)
    }

    static func contains(distance: CGFloat, size: CGFloat) -> Bool {
        (innerRadius * size / diameter...size / 2).contains(distance)
    }

    /// Returns the option under a point in the ring’s coordinate space. The center
    /// and outer margin always miss, even when `includeDisabled` is true.
    static func option(at point: CGPoint, center: CGPoint, size: CGFloat, screen: WheelScreen,
                       includeDisabled: Bool = false) -> WheelOption? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let distance = hypot(dx, dy)
        guard contains(distance: distance, size: size) else { return nil }
        // Angles run clockwise from the top, just like the icons and their highlights.
        let angle = atan2(dx, -dy) * 180 / .pi
        guard let option = screen.sectors.first(where: { $0.contains(angle) })?.option,
            includeDisabled || screen.isEnabled(option)
        else { return nil }
        return option
    }
}
