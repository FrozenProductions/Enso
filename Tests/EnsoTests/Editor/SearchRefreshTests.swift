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
    try await waitUntil { !search.isPending }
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
    // Wait past the debounce to confirm closing cancelled the pending refresh.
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
    let currentTint = try #require(color(0))
    let otherTint = try #require(color(2))
    #expect(currentTint != otherTint)
    search.move(backward: true)
    #expect(ruler.currentMatch == 5)
    #expect(color(0) == otherTint)
    #expect(color(5) == currentTint)
    editor.insertionPointColor = .systemGreen
    search.updateAccent()
    #expect(color(5) != currentTint)
    search.close()
    #expect(ruler.matchLines.isEmpty)
    #expect(ruler.currentMatch == nil)
    #expect(color(5) == nil)
}
