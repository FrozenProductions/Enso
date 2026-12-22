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

@Test @MainActor func frequentMatchesRemainNavigableAndReplaceable() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let workspace = ScriptWorkspace(preferences: EditorPreferences(defaults: defaults))
        let search = workspace.search
        var options = workspace.editor.options
        options.syntaxHighlighting = false
        workspace.editor.apply(options)
        let lines = 5_000
        workspace.editor.load(String(repeating: "local a = data\n", count: lines))
        search.show()
        search.query = "a"
        search.refresh()
        #expect(search.matches.count == lines * 4)
        let last = try #require(search.matches.last)
        #expect(search.firstMatch(overlapping: last) == lines * 4 - 1)
        let layout = try #require(workspace.editor.layoutManager)
        #expect(layout.temporaryAttribute(.backgroundColor, atCharacterIndex: last.location, effectiveRange: nil) == nil)
        search.move(backward: true)
        #expect(search.index == lines * 4 - 1)
        search.replacement = "x"
        search.replace(all: true)
        #expect(workspace.editor.string == String(repeating: "locxl x = dxtx\n", count: lines))
        #expect(search.matches.isEmpty)
    }
}

@Test @MainActor func searchDrawingIncludesMultilineAndZeroWidthMatches() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let workspace = ScriptWorkspace(preferences: EditorPreferences(defaults: defaults))
        workspace.editor.load("abc\ndef\n")
        let search = workspace.search
        search.show()
        search.options.regex = true
        search.query = #"c\nd|\z"#
        search.refresh()
        #expect(search.firstMatch(overlapping: NSRange(0..<2)) == nil)
        #expect(search.firstMatch(overlapping: NSRange(2..<4)) == 0)
        #expect(search.firstMatch(overlapping: NSRange(4..<8)) == 0)
        #expect(search.firstMatch(overlapping: NSRange(5..<8)) == nil)
        #expect(search.firstMatch(overlapping: NSRange(8..<9)) == 1)
        search.close()
        #expect(search.firstMatch(overlapping: NSRange(0..<9)) == nil)
    }
}
