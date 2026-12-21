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
