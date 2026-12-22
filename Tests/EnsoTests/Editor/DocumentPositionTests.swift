import Foundation
import Testing

@testable import Enso

@Test func documentPositionClampsAfterExternalEdits() {
    let saved = DocumentPosition(selection: NSRange(3..<9), anchor: 8, offset: .zero)
    #expect(saved.selection(in: "123456789") == NSRange(3..<9))
    #expect(saved.selection(in: "12345") == NSRange(3..<5))
    #expect(saved.selection(in: "12") == NSRange(2..<2))
    #expect(saved.selection(in: "") == NSRange(0..<0))
    #expect(saved.anchor(in: "12") == 1)
    #expect(saved.anchor(in: "") == nil)
}

@Test func documentPositionAvoidsSplittingNewUnicodeCharacters() {
    let caret = DocumentPosition(selection: NSRange(2..<2), anchor: 2, offset: .zero)
    #expect(caret.selection(in: "a🌙b") == NSRange(1..<1))
    #expect(caret.anchor(in: "a🌙b") == 1)
    let selected = DocumentPosition(selection: NSRange(2..<4), anchor: 0, offset: .zero)
    #expect(selected.selection(in: "a🌙e\u{301}") == NSRange(1..<5))
    #expect(selected.anchor(in: "a🌙e\u{301}") == 0)
}

@Test func documentPositionsUseStandardizedPathsAndKeepIndependentViewports() {
    var history = DocumentPositions()
    let first = URL(fileURLWithPath: "/one/script.luau")
    let second = URL(fileURLWithPath: "/two/script.luau")
    history.remember(DocumentPosition(selection: NSRange(4..<9), anchor: 100, offset: CGPoint(x: 80, y: 7)), for: first)
    history.remember(DocumentPosition(selection: NSRange(1..<1), anchor: nil, offset: .zero), for: second)
    let restored = history.take(URL(fileURLWithPath: "/one/sub/../script.luau"))
    #expect(restored?.selection == NSRange(4..<9))
    #expect(restored?.anchor == 100)
    #expect(restored?.offset == CGPoint(x: 80, y: 7))
    #expect(history.take(first) == nil)
    #expect(history.take(second)?.selection == NSRange(1..<1))
}

@Test func documentPositionsEvictLeastRecentlyUsedFile() {
    var history = DocumentPositions()
    let files = (0...50).map { URL(fileURLWithPath: "/scripts/\($0).luau") }
    let position = DocumentPosition(selection: NSRange(0..<0), anchor: nil, offset: .zero)
    for file in files.prefix(50) { history.remember(position, for: file) }
    history.remember(position, for: files[0])
    history.remember(position, for: files[50])
    #expect(history.take(files[1]) == nil)
    #expect(history.take(files[0]) != nil)
    #expect(history.take(files[50]) != nil)
}
