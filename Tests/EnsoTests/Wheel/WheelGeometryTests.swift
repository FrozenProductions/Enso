import SwiftUI
import Testing

@testable import Enso

@Test func wheelPlacement() {
    let screen = CGRect(x: -1600, y: 120, width: 1600, height: 900)
    let pointer = CGPoint(x: -400, y: 500)
    #expect(WheelPosition.center.center(screen: screen, pointer: pointer, diameter: 400) == CGPoint(x: -800, y: 570))
    #expect(WheelPosition.cursor.center(screen: screen, pointer: pointer, diameter: 400) == pointer)
    let corner = CGPoint(x: -1599, y: 1019)
    #expect(WheelPosition.cursor.center(screen: screen, pointer: corner, diameter: 400) == CGPoint(x: -1400, y: 820))
}

@Test(arguments: [CGFloat(WheelMetrics.sizes.lowerBound), CGFloat(WheelMetrics.sizes.upperBound)])
func wheelClickTargets(size: CGFloat) {
    let files = wheelTestScripts(7)
    let screens: [WheelScreen] = [
        .main, .scripts, .library(ScriptPage([])), .library(ScriptPage(files)),
        .library(ScriptPage(files, page: 1)), .scriptActions(files[0], page: 0),
    ]
    let center = CGPoint(x: size / 2, y: size / 2)
    let side = WheelMetrics.panelSide(for: size)
    let panel = CGSize(width: side, height: side)
    for screen in screens {
        let layout = WheelLayout(screen)
        for slice in screen.sectors {
            let icon = WheelGeometry.iconCenter(angle: slice.center, size: size)
            let offset = CGPoint(x: icon.x - center.x, y: icon.y - center.y)
            let windowPoint = CGPoint(x: icon.x + WheelMetrics.panelInset, y: side - WheelMetrics.panelInset - icon.y)
            let pointer = WheelGeometry.offset(fromWindowPoint: windowPoint, in: panel)
            let expected = screen.isEnabled(slice.option) ? slice.option : nil
            #expect(layout.slice(at: offset, size: size)?.option == expected)
            #expect(layout.slice(at: pointer, size: size, includeDisabled: true)?.option == slice.option)
            #expect(layout.slice(at: pointer, size: size)?.option == expected)
        }
    }
    let main = WheelLayout(.main)
    let radii = WheelGeometry.ringRadii(for: size)
    let inner = radii.lowerBound
    let rect = CGRect(x: 17, y: 23, width: size, height: size)
    let path = WheelRing().path(in: rect)
    #expect(WheelGeometry.contains(distance: inner, size: size))
    #expect(WheelGeometry.contains(distance: size / 2, size: size))
    for radius in [0, inner - 1, inner + 1, size / 2 - 1, size / 2 + 1] {
        let point = CGPoint(x: radius, y: 0)
        let expected: WheelOption? = radius > inner && radius < size / 2 ? .roblox : nil
        #expect(path.contains(CGPoint(x: rect.midX + radius, y: rect.midY)) == (expected != nil))
        #expect(main.slice(at: point, size: size)?.option == expected)
    }
}
