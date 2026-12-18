import Foundation
import Testing

@testable import Enso

private let scripts = (0...ScriptPage.capacity).map {
    ScriptFile(url: URL(fileURLWithPath: "/script\($0).luau"), modified: .distantPast)
}

@Test func reorderPreviewsInsertionAndSavesOnDrop() {
    let navigation = WheelNavigation(startingAt: .scriptList) { scripts }
    navigation.dragScript(scripts[0], to: .file(scripts[2]), at: .zero)
    let expected = [scripts[1], scripts[2], scripts[0]] + scripts.dropFirst(3)
    #expect(navigation.files == expected)
    #expect(navigation.reorder?.canDrop == true)
    var saved: [ScriptFile] = []
    navigation.finishReorder(commit: true) { saved = $0 }
    #expect(saved == expected)
    #expect(navigation.reorder == nil)
}

@Test func dragToPartialLastPageAndCancel() {
    let navigation = WheelNavigation(startingAt: .scriptList) { scripts }
    navigation.dragScript(scripts[1], to: .next, at: .zero)
    #expect(navigation.reorder?.canDrop == false)
    #expect(navigation.turnDragPage())
    navigation.dragScript(scripts[1], to: .next, at: .zero)
    #expect(navigation.reorder?.canDrop == true)
    #expect(navigation.files.last == scripts[1])
    #expect(!navigation.turnDragPage())
    navigation.dragScript(scripts[1], to: nil, at: .zero)
    #expect(navigation.reorder?.canDrop == false)
    navigation.finishReorder(commit: false) { _ in Issue.record("Cancelled drag saved") }
    #expect(navigation.screen == .library(ScriptPage(scripts)))
    #expect(navigation.files == scripts)
}

@Test func dragBackToFirstPageAndChooseSlot() {
    let navigation = WheelNavigation()
    navigation.showScripts(scripts, page: 1)
    let file = scripts[ScriptPage.capacity]
    navigation.dragScript(file, to: .previous, at: .zero)
    #expect(navigation.turnDragPage())
    navigation.dragScript(file, to: .back, at: .zero)
    #expect(navigation.reorder?.canDrop == true)
    #expect(!navigation.turnDragPage())
    navigation.dragScript(file, to: .file(scripts[0]), at: .zero)
    #expect(navigation.files == [file] + scripts.dropLast())
}
