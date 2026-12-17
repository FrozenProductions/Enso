import Foundation
import Testing

@testable import Enso

@Test @MainActor func hapticsRequireCrossingBetweenTwoLiveSectors() {
    let navigation = WheelNavigation()
    var ticks = 0
    let wheel = WheelView(navigation: navigation, onSectorCross: { ticks += 1 })
    let center = CGPoint(x: WheelGeometry.diameter / 2, y: WheelGeometry.diameter / 2)
    let top = CGPoint(x: center.x, y: center.y - 120)
    let right = CGPoint(x: center.x + 120, y: center.y)

    wheel.notifySectorCross(from: top, to: .roblox) // Not presented yet.
    navigation.isPresented = true
    wheel.notifySectorCross(from: nil, to: .scripts) // First hover.
    wheel.notifySectorCross(from: top, to: .scripts)
    wheel.notifySectorCross(from: right, to: nil) // Left the wheel.
    wheel.notifySectorCross(from: center, to: .settings)
    #expect(ticks == 0)
    wheel.notifySectorCross(from: top, to: .roblox)
    #expect(ticks == 1)

    navigation.showScripts([])
    // Previously right was Roblox; on this page it is a disabled Next arrow.
    wheel.notifySectorCross(from: right, to: .createScript)
    wheel.notifySectorCross(from: top, to: .createScript)
    #expect(ticks == 1)
}
