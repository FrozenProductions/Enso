import Foundation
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

@Test(arguments: [280.0, 480.0])
func wheelClickTargets(size: CGFloat) {
    let files = wheelTestScripts(7)
    let screens: [WheelScreen] = [
        .main, .scripts, .library(ScriptPage([])), .library(ScriptPage(files)),
        .library(ScriptPage(files, page: 1)), .scriptActions(files[0], page: 0),
    ]
    let center = CGPoint(x: size / 2, y: size / 2)
    for screen in screens {
        let layout = WheelLayout(screen)
        for slice in screen.sectors {
            let icon = WheelGeometry.iconCenter(angle: slice.center, size: size)
            let expected = screen.isEnabled(slice.option) ? slice.option : nil
            #expect(layout.slice(at: CGPoint(x: icon.x - center.x, y: icon.y - center.y), size: size)?.option == expected)
        }
    }
    let main = WheelLayout(.main)
    let inner = WheelGeometry.innerRadius * size / WheelGeometry.diameter
    for radius in [0, inner - 1, inner + 1, size / 2 - 1, size / 2 + 1] {
        let point = CGPoint(x: radius, y: 0)
        let expected: WheelOption? = radius > inner && radius < size / 2 ? .roblox : nil
        #expect(main.slice(at: point, size: size)?.option == expected)
    }
}

@Test func wheelHitCacheRespectsSizeAndDisabledTargets() {
    let layout = WheelLayout(.library(ScriptPage([])))
    let right = CGPoint(x: 150, y: 0)
    #expect(layout.slice(at: right, size: 368) == nil)
    #expect(layout.slice(at: right, size: 368, includeDisabled: true)?.option == .next)
    #expect(layout.slice(at: right, size: 368) == nil)
    #expect(layout.slice(at: right, size: 280, includeDisabled: true) == nil)
}

@Test func wheelLayoutTracksNavigationAndReorder() {
    let files = wheelTestScripts(7)
    let navigation = WheelNavigation()
    func check(_ sourceLocation: SourceLocation = #_sourceLocation) {
        let screen = navigation.screen
        let fresh = screen.sectors
        #expect(navigation.layout.sectors == fresh, sourceLocation: sourceLocation)
        #expect(navigation.controls == fresh.map(\.option).filter(screen.isEnabled), sourceLocation: sourceLocation)
    }
    func select(_ option: WheelOption) {
        navigation.select(option) { _ in Issue.record("Unexpected host action") }
        check()
    }

    check()
    select(.scripts)
    navigation.showScripts(files)
    check()
    let layout = navigation.layout
    navigation.stepFocus(backward: false)
    #expect(navigation.layout === layout)
    select(.next)
    select(.previous)
    select(.file(files[0]))
    let moved = Array(files.reversed())
    navigation.refresh(moved, replacing: files[0], with: files[0].url)
    check()
    select(.back)
    select(.file(files[0]))
    navigation.refresh(files, replacing: files[0], with: nil)
    check()
    select(.previous)
    navigation.dragScript(files[0], to: .file(files[1]), at: .zero)
    check()
    navigation.dragScript(files[0], to: .next, at: .zero)
    #expect(navigation.turnDragPage())
    check()
    navigation.finishReorder(commit: false) { _ in Issue.record("Unexpected save") }
    check()
    navigation.dragScript(files[0], to: .file(files[1]), at: .zero)
    navigation.finishReorder(commit: true) { _ in }
    check()
    navigation.fallbackToHome()
    check()
}
