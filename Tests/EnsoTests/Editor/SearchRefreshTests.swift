import AppKit
import Testing

@testable import Enso

@Test @MainActor func debouncedSearchUsesLatestQueryAndDocument() async throws {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
    let search = workspace.search
    workspace.editor.load("abc ab")
    search.show()
    search.query = "a"
    search.query = "abc"
    #expect(search.isPending)
    #expect(search.matches.isEmpty)
    workspace.editor.insertText("abc ", replacementRange: NSRange(location: 0, length: 0))
    for _ in 0..<100 {
        if !search.isPending { break }
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(!search.isPending)
    #expect(search.matches.count == 2)

    search.query = "ab"
    search.move()
    #expect(!search.isPending)
    #expect(search.matches.count == 3)
    search.query = "abc"
    search.replacement = "x"
    search.replace(all: true)
    #expect(workspace.editor.string == "x x ab")
    #expect(search.matches.isEmpty)
    search.query = "x"
    search.close()
    try await Task.sleep(for: .milliseconds(150))
    #expect(!search.isPending)
    #expect(search.matches.isEmpty)
}

@Test @MainActor func matchTintsAndRulerDotsFollowNavigationAndClose() throws {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
    let editor = workspace.editor
    let search = workspace.search
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
    scroll.documentView = editor
    let ruler = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
    ruler.configure(for: editor)
    scroll.verticalRulerView = ruler
    scroll.hasVerticalRuler = true
    let layout = try #require(editor.layoutManager)
    func color(_ offset: Int) -> NSColor? {
        layout.temporaryAttribute(.backgroundColor, atCharacterIndex: offset, effectiveRange: nil) as? NSColor
    }
    editor.insertionPointColor = .systemPurple
    editor.load("x x\n\nx")
    search.show()
    search.query = "x"
    search.refresh()
    #expect(ruler.matchLines == [0, 2])
    #expect(ruler.currentMatch == 0)
    #expect(color(0) == NSColor.systemPurple.withAlphaComponent(0.4))
    #expect(color(2) == NSColor.labelColor.withAlphaComponent(0.15))
    search.move(backward: true)
    #expect(ruler.currentMatch == 5)
    #expect(color(0) == NSColor.labelColor.withAlphaComponent(0.15))
    editor.insertionPointColor = .systemGreen
    search.updateAccent()
    #expect(color(5) == NSColor.systemGreen.withAlphaComponent(0.4))
    search.close()
    #expect(ruler.matchLines.isEmpty)
    #expect(ruler.currentMatch == nil)
    #expect(color(5) == nil)
}
