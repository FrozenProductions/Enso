import SwiftUI
import Testing

@testable import Enso

@Test func entranceRespectsMotionPreferences() {
    for motion in [
        WheelEntrance(milliseconds: 130, reduceMotion: true),
        WheelEntrance(milliseconds: 0, reduceMotion: false),
    ] {
        #expect(motion.expansion == nil)
        #expect(motion.collapse == nil)
    }
    let motion = WheelEntrance(milliseconds: 130, reduceMotion: false)
    #expect(motion.expansion != nil)
    #expect(motion.collapse != nil)
}

@Test(arguments: [14.0, 184.0, 480.0])
func animatedRingMatchesHitGeometry(diameter: CGFloat) {
    let rect = CGRect(x: 0, y: 0, width: diameter, height: diameter)
    let path = WheelRing().path(in: rect)
    let inner = diameter * WheelGeometry.innerRadius / WheelGeometry.diameter
    for distance in [0, inner - 1, inner + 1, diameter / 2 - 1, diameter / 2 + 1] {
        let point = CGPoint(x: rect.midX + distance, y: rect.midY)
        #expect(
            path.cgPath.contains(point) == WheelGeometry.contains(distance: distance, size: diameter),
            "distance \(distance), inner \(inner)")
    }
}
