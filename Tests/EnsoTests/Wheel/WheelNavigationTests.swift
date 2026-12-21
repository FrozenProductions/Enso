import Foundation
import Testing

@testable import Enso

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

@Test func pagedScriptsReturnToWheel() {
    let files = wheelTestScripts(13)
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
    let screen = WheelScreen.library(ScriptPage(wheelTestScripts(fileCount)))
    let sectors = screen.sectors
    #expect(sectors.count == max(1, fileCount) + 2)
    for degree in 0..<360 {
        let unusedBottom = fileCount < 2 && (113...247).contains(degree)
        #expect(sectors.filter { $0.contains(Double(degree)) }.count == (unusedBottom ? 0 : 1))
    }
}

@Test func scriptActionBoundaries() {
    let file = wheelTestScripts(1)[0]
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

@Test func scriptActionKeyboardFocusCyclesAndInvokesOnlyCurrentFile() {
    let files = wheelTestScripts(8)
    let file = files[7]
    let nav = WheelNavigation()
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
}

@Test func refreshUpdatesScriptActionSelection() {
    let files = wheelTestScripts(8)
    let file = files[7]
    let nav = WheelNavigation()
    nav.showScripts(files, page: 1)
    nav.select(.file(file)) { _ in }
    nav.select(.scriptAction(.open, file)) { _ in }
    let updated = ScriptFile(url: file.url, modified: .now, fileNumber: file.fileNumber)
    let sorted = [updated] + files.dropLast()
    nav.refresh(sorted, replacing: file, with: file.url)
    #expect(nav.screen == .scriptActions(updated, page: 0))
    #expect(nav.focus == .scriptAction(.open, updated))
    nav.select(.back) { _ in }
    #expect(nav.screen == .library(ScriptPage(sorted, page: 0)))
    #expect(nav.focus == .file(updated))
}

@Test func refreshFallsBackWhenReplacedFileIdentityChanges() {
    let files = wheelTestScripts(8)
    let last = files[6]
    let nav = WheelNavigation()
    nav.showScripts(files, page: 1)
    nav.select(.file(last)) { _ in }
    let replacement = ScriptFile(url: last.url, modified: .now, fileNumber: 99)
    let refreshed = Array(files.prefix(6)) + [replacement, files[7]]
    nav.refresh(refreshed, replacing: last, with: last.url)
    #expect(nav.screen == .library(ScriptPage(refreshed, page: 1)))
    #expect(nav.focus == .file(replacement))
}

@Test func refreshRemovingFilesClampsFocusAndFallsBackToCreateScript() {
    let files = wheelTestScripts(8)
    let last = files[6]
    let nav = WheelNavigation()
    nav.showScripts(Array(files.prefix(7)), page: 1)
    nav.select(.file(last)) { _ in }
    nav.refresh(Array(files.prefix(6)), replacing: last, with: nil)
    #expect(nav.screen == .library(ScriptPage(Array(files.prefix(6)))))
    #expect(nav.focus == .file(files[5]))

    var invoked: [WheelOption] = []
    nav.showScripts([last])
    nav.select(.file(last)) { invoked.append($0) }
    nav.refresh([], replacing: last, with: nil)
    #expect(nav.focus == .createScript)
    #expect(invoked.isEmpty)
}

@Test func pointerBackRestoresSelectionWithoutKeyboardOutline() {
    let files = wheelTestScripts(8)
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

@Test func wheelHighlightKeepsTheShortestRotationAcrossZero() {
    let first = WheelHighlight(previous: nil, angle: 315)
    let forward = WheelHighlight(previous: first, angle: 45)
    #expect(forward.rotation == 405)
    #expect(forward.transitionID == first.transitionID)
    let backward = WheelHighlight(previous: forward, angle: 315)
    #expect(backward.rotation == 315)
    let opposite = WheelHighlight(previous: backward, angle: 135)
    #expect(opposite.transitionID != backward.transitionID)
}
