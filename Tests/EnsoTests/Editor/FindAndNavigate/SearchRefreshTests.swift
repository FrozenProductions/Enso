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
