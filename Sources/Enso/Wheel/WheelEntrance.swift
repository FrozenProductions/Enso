import SwiftUI

struct WheelEntrance {
    let duration: TimeInterval

    init(milliseconds: Double, reduceMotion: Bool) {
        duration = reduceMotion ? 0 : min(milliseconds * 2.4 / 1000, 0.5)
    }

    var expansion: Animation? {
        duration > 0 ? .timingCurve(0.22, 0.7, 0.25, 1, duration: duration) : nil
    }

    var collapse: Animation? {
        duration > 0 ? .easeInOut(duration: duration * 0.75) : nil
    }
}

struct WheelPose {
    let presented: Bool

    var progress: CGFloat { presented ? 1 : 0 }

    // Positive angles turn clockwise in SwiftUI. Opening unwinds this quarter turn.
    var rotation: Angle { presented ? .zero : .degrees(90) }
}
