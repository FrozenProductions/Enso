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

private func scripts(_ count: Int) -> [ScriptFile] {
    (0..<count).map {
        ScriptFile(url: URL(fileURLWithPath: "/virtual/\($0).luau"), modified: .distantPast, fileNumber: UInt64($0))
    }
}

@Test(arguments: [280.0, 480.0])
func wheelClickTargets(size: CGFloat) {
    let files = scripts(7)
    let screens: [WheelScreen] = [
        .main, .scripts, .library(ScriptPage([])), .library(ScriptPage(files)),
        .library(ScriptPage(files, page: 1)), .scriptActions(files[0], page: 0),
    ]
    let center = CGPoint(x: size / 2, y: size / 2)
    for screen in screens {
        for slice in screen.sectors {
            let icon = WheelGeometry.iconCenter(angle: slice.center, size: size)
            let expected = screen.isEnabled(slice.option) ? slice.option : nil
            #expect(WheelGeometry.option(at: icon, center: center, size: size, screen: screen) == expected)
        }
    }
    let inner = WheelGeometry.innerRadius * size / WheelGeometry.diameter
    for radius in [0, inner - 1, inner + 1, size / 2 - 1, size / 2 + 1] {
        let point = CGPoint(x: center.x + radius, y: center.y)
        let expected: WheelOption? = radius > inner && radius < size / 2 ? .roblox : nil
        #expect(WheelGeometry.option(at: point, center: center, size: size, screen: .main) == expected)
    }
}

@Test func scriptsNavigation() {
    let navigation = WheelNavigation()
    var actions: [WheelOption] = []
    #expect(navigation.screen == .main)
    navigation.select(.scripts) { actions.append($0) }
    #expect(navigation.screen.options == [.viewScripts, .createScript, .back])
    navigation.select(.createScript) { actions.append($0) }
    #expect(navigation.screen == .scripts)
    navigation.select(.viewScripts) { actions.append($0) }
    navigation.select(.back) { actions.append($0) }
    #expect(navigation.screen == .main)
    navigation.select(.settings) { actions.append($0) }
    navigation.select(.quit) { actions.append($0) }
    #expect(actions == [.createScript, .viewScripts, .settings, .quit])
}

@Test func scriptsWheelSplit() {
    let slices = WheelScreen.scripts.sectors
    for (degree, option): (Double, WheelOption) in [(0, .viewScripts), (90, .createScript), (180, .back)] {
        #expect(slices.filter { $0.contains(degree) }.map(\.option) == [option])
    }
}

@Test func scriptsWheelTakesShortTurns() {
    for start in [-360.0, 360] {
        var highlight = WheelHighlight(rotation: start)
        highlight.move(to: WheelScreen.scripts.angle(for: .viewScripts))
        #expect(highlight.rotation == start + 45)
        highlight.move(to: WheelScreen.scripts.angle(for: .back))
        #expect(highlight.rotation == start - 90)
        #expect(highlight.transitionID == 0)
        highlight.move(to: WheelScreen.main.angle(for: .roblox))
        #expect(highlight.transitionID == 1)
    }
}

@Test func pagedScriptsReturnToWheel() {
    let files = scripts(13)
    let navigation = WheelNavigation()
    var opened: [WheelOption] = []
    navigation.showScripts(files)
    guard case .library(let first) = navigation.screen else {
        Issue.record("Expected library")
        return
    }
    #expect(first.files == Array(files.prefix(6)))
    navigation.select(.next) { opened.append($0) }
    #expect(navigation.screen == .library(ScriptPage(files, page: 1)))
    navigation.select(.next) { opened.append($0) }
    #expect(navigation.controls == [.file(files[12]), .previous])
    navigation.select(.next) { opened.append($0) }
    navigation.select(.file(files[12])) { opened.append($0) }
    #expect(navigation.screen == .scriptActions(files[12], page: 2))
    navigation.select(.scriptAction(.open, files[12])) { opened.append($0) }
    navigation.select(.back) { opened.append($0) }
    navigation.select(.previous) { opened.append($0) }
    #expect(navigation.screen == .library(ScriptPage(files, page: 1)))
    navigation.select(.previous) { opened.append($0) }
    #expect(navigation.screen == .library(first))
    navigation.select(.back) { opened.append($0) }
    #expect(navigation.screen == .scripts)
    #expect(opened == [.scriptAction(.open, files[12])])
}

@Test(arguments: 0...6)
func scriptPageCoverage(fileCount: Int) {
    let screen = WheelScreen.library(ScriptPage(scripts(fileCount)))
    let sectors = screen.sectors
    #expect(sectors.count == max(1, fileCount) + 2)
    #expect(screen.angle(for: .back) == 270)
    #expect(screen.angle(for: .next) == 90)
    #expect(sectors.first { $0.option == .back }?.width == 45)
    #expect(sectors.first { $0.option == .next }?.width == 45)
    for degree in 0..<360 {
        let unusedBottom = fileCount < 2 && (113...247).contains(degree)
        #expect(sectors.filter { $0.contains(Double(degree)) }.count == (unusedBottom ? 0 : 1))
    }
}

@Test func scriptActionBoundaries() {
    let file = scripts(1)[0]
    let screen = WheelScreen.scriptActions(file, page: 1)
    let size = WheelGeometry.diameter
    let execute = WheelOption.scriptAction(.execute, file)
    let open = WheelOption.scriptAction(.open, file)
    let delete = WheelOption.scriptAction(.trash, file)
    for (boundary, before, after): (Double, WheelOption, WheelOption) in [
        (0, open, execute), (180, execute, delete),
        (247.5, delete, .back), (292.5, .back, open),
    ] {
        for (angle, expected) in [(boundary - 0.01, before), (boundary + 0.01, after)] {
            let point = WheelGeometry.point(center: .zero, angle: angle, radius: WheelGeometry.iconRadius)
            #expect(WheelGeometry.option(at: point, center: .zero, size: size, screen: screen) == expected)
        }
        #expect(screen.sectors.filter { $0.contains(boundary) }.map(\.option) == [after])
    }
}

@Test func scriptActionKeyboardBackAndRefreshKeepSelection() {
    let files = scripts(8)
    let nav = WheelNavigation()
    let file = files[7]
    var invoked: [WheelOption] = []
    nav.showScripts(files, page: 1)
    nav.select(.file(file)) { invoked.append($0) }
    #expect(invoked.isEmpty)
    #expect(nav.controls == [.scriptAction(.execute, file), .scriptAction(.open, file),
                             .scriptAction(.trash, file), .back])
    for next in nav.controls {
        nav.stepFocus(backward: false)
        #expect(nav.focus == next)
    }
    nav.stepFocus(backward: false)
    #expect(nav.focus == .scriptAction(.execute, file))
    nav.stepFocus(backward: true)
    #expect(nav.focus == .back)
    nav.select(.scriptAction(.execute, files[6])) { invoked.append($0) }
    #expect(invoked.isEmpty)
    let execute = WheelOption.scriptAction(.execute, file)
    nav.select(execute, showingFocus: true) { invoked.append($0) }
    #expect(nav.visibleFocus == execute)
    #expect(invoked == [execute])

    nav.select(.scriptAction(.open, file)) { _ in }
    let updated = ScriptFile(url: file.url, modified: .now, fileNumber: file.fileNumber)
    let sorted = [updated] + files.dropLast()
    nav.refresh(sorted, replacing: file, with: file.url)
    #expect(nav.screen == .scriptActions(updated, page: 0))
    #expect(nav.focus == .scriptAction(.open, updated))
    nav.select(.back) { invoked.append($0) }
    #expect(nav.focus == .file(updated))

    nav.showScripts(files, page: 1)
    let last = files[6]
    nav.select(.file(last)) { invoked.append($0) }
    let replacement = ScriptFile(url: last.url, modified: .now, fileNumber: 99)
    let refreshed = Array(files.prefix(6)) + [replacement, file]
    nav.refresh(refreshed, replacing: last, with: last.url)
    #expect(nav.screen == .library(ScriptPage(refreshed, page: 1)))
    #expect(nav.focus == .file(replacement))

    nav.showScripts(Array(files.prefix(7)), page: 1)
    nav.select(.file(last)) { invoked.append($0) }
    nav.refresh(Array(files.prefix(6)), replacing: last, with: nil)
    #expect(nav.screen == .library(ScriptPage(Array(files.prefix(6)))))
    #expect(nav.focus == .file(files[5]))
    nav.showScripts([last])
    nav.select(.file(last)) { invoked.append($0) }
    nav.refresh([], replacing: last, with: nil)
    #expect(nav.focus == .createScript)
    #expect(invoked == [execute])
}

@Test func pointerBackRestoresSelectionWithoutKeyboardOutline() {
    let files = scripts(8)
    let file = files[7]
    let nav = WheelNavigation()
    nav.showScripts(files, page: 1)
    nav.select(.file(file)) { _ in }
    #expect(nav.visibleFocus == nil)
    nav.stepFocus(backward: true)
    #expect(nav.visibleFocus == .back)
    nav.select(.back) { _ in }
    #expect(nav.screen == .library(ScriptPage(files, page: 1)))
    #expect(nav.focus == .file(file))
    #expect(nav.visibleFocus == nil)

    nav.select(.file(file), showingFocus: true) { _ in }
    nav.stepFocus(backward: true)
    #expect(nav.visibleFocus == .back)
    nav.select(.back, showingFocus: true) { _ in }
    #expect(nav.visibleFocus == .file(file))
}

@Test func scriptListTitlesAbbreviateCharactersWithoutChangingFullTitle() {
    let short = "Night script"
    let exact = String(repeating: "界", count: 22)
    let prefix = "A" + String(repeating: "👩🏽‍💻", count: 10)
    let suffix = String(repeating: "e\u{301}", count: 9) + "Z"
    let long = prefix + "middle-part" + suffix

    for (name, display) in [(short, short), (exact, exact), (long, prefix + "…" + suffix)] {
        let path = URL(fileURLWithPath: "/virtual").appendingPathComponent(name + ".luau")
        let file = ScriptFile(url: path, modified: .distantPast)
        let option = WheelOption.file(file)
        #expect(option.displayTitle == display)
        #expect(option.title == name)
    }
}
