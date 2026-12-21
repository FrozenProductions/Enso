import Foundation
import Testing

@testable import Enso

@Test @MainActor func hapticsRequireCrossingBetweenTwoLiveSectors() {
    let navigation = WheelNavigation()
    var ticks = 0
    let wheel = WheelView(navigation: navigation, onSectorCross: { ticks += 1 })
    let center = CGPoint.zero
    let top = CGPoint(x: 0, y: -120)
    let right = CGPoint(x: 120, y: 0)

    wheel.notifySectorCross(from: top, to: right) // Not presented yet.
    navigation.isPresented = true
    wheel.notifySectorCross(from: nil, to: top) // First hover.
    wheel.notifySectorCross(from: top, to: top)
    wheel.notifySectorCross(from: right, to: center) // Left the wheel.
    wheel.notifySectorCross(from: center, to: right)
    #expect(ticks == 0)
    wheel.notifySectorCross(from: top, to: right)
    #expect(ticks == 1)

    navigation.showScripts([])
    // Previously right was Roblox; on this page it is a disabled Next arrow.
    wheel.notifySectorCross(from: right, to: top)
    wheel.notifySectorCross(from: top, to: top)
    #expect(ticks == 1)
}

@Test @MainActor func pagingReevaluatesThePreviousHitBeforeTicking() {
    let navigation = WheelNavigation()
    navigation.showScripts(wheelTestScripts(7))
    navigation.isPresented = true
    var ticks = 0
    let wheel = WheelView(navigation: navigation, onSectorCross: { ticks += 1 })
    let right = CGPoint(x: 120, y: 0)
    let top = CGPoint(x: 0, y: -120)
    wheel.notifySectorCross(from: top, to: right)
    #expect(ticks == 1)
    navigation.select(.next) { _ in }
    wheel.notifySectorCross(from: right, to: top)
    wheel.notifySectorCross(from: top, to: CGPoint(x: 1, y: -120))
    #expect(ticks == 1)
    wheel.notifySectorCross(from: top, to: CGPoint(x: -120, y: 0))
    #expect(ticks == 2)
}
