import AppKit
import Testing

@testable import Enso

@MainActor
private func makeSearchWorkspace() throws -> (ScriptWorkspace, () -> Void) {
    _ = NSApplication.shared
    let suite = "EnsoTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    let workspace = ScriptWorkspace(preferences: EditorPreferences(defaults: defaults))
    return (workspace, { defaults.removePersistentDomain(forName: suite) })
}

@Test @MainActor func searchUsesLiteralUTF16RangesAndWraps() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let editor = workspace.editor
    let search = workspace.search
    editor.load("🌙 a.b axb A.b a.b")
    editor.setSelectedRange(NSRange(location: 3, length: 3))
    search.show()
    #expect(search.query == "a.b")
    #expect(search.options == EditorSearchOptions())
    #expect(search.matches == [3, 11, 15].map { NSRange(location: $0, length: 3) })
    search.options.matchCase = true
    #expect(search.matches == [NSRange(location: 3, length: 3), NSRange(location: 15, length: 3)])
    search.move(backward: true)
    #expect(search.index == 1)
    search.move()
    #expect(search.index == 0)
    search.close()
    #expect(editor.string == "🌙 a.b axb A.b a.b")
}

@Test @MainActor func replaceCurrentAdvancesAndSupportsDeletion() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let search = workspace.search
    workspace.editor.load("abc abc abc")
    search.show()
    search.query = "abc"
    search.move()
    search.replacement = "abc!"
    search.replace()
    #expect(workspace.editor.string == "abc abc! abc")
    #expect(search.index == 2)
    search.replacement = ""
    search.replace()
    #expect(workspace.editor.string == "abc abc! ")
    #expect(search.index == 0)
    search.query = ""
    search.replace(all: true)
    #expect(search.matches.isEmpty)
    #expect(workspace.editor.string == "abc abc! ")
}

@Test @MainActor func replaceAllIsOneUndoableEdit() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 460, height: 300),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    workspace.window = window
    window.contentView = workspace.editor
    let original = "local a = '🌙'\nreturn '🌙'"
    workspace.editor.load(original)
    let search = workspace.search
    search.show()
    search.query = "🌙"
    search.replacement = "$1"
    search.replace(all: true)
    #expect(workspace.editor.string == "local a = '$1'\nreturn '$1'")
    #expect(search.matches.isEmpty)
    #expect(window.isDocumentEdited)
    let undo = try #require(workspace.editor.undoManager)
    undo.undo()
    search.refresh()
    #expect(workspace.editor.string == original)
    #expect(search.matches.count == 2)
}

@Test @MainActor func wholeWordUsesIdentifierBoundariesAndLiteralReplacement() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let search = workspace.search
    workspace.editor.load("Cat cat_2 scat cat2 écat cat.")
    search.show()
    search.query = "cat"
    search.options.wholeWord = true
    #expect(search.matches.count == 2)
    search.replacement = "$1"
    search.replace(all: true)
    #expect(workspace.editor.string == "$1 cat_2 scat cat2 écat $1.")
}

@Test @MainActor func regexCapturesUseTheOriginalMatchForSingleAndAll() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let search = workspace.search
    workspace.editor.load("🌙 item12 ITEM34 item56 item78x")
    search.show()
    search.options = EditorSearchOptions(wholeWord: true, regex: true)
    search.query = #"item(\d+)"#
    search.refresh()
    #expect(search.matches.count == 3)
    search.move()
    search.replacement = "slot_$1"
    search.replace()
    #expect(workspace.editor.string == "🌙 item12 slot_34 item56 item78x")
    search.replace(all: true)
    #expect(workspace.editor.string == "🌙 slot_12 slot_34 slot_56 item78x")
}

@Test @MainActor func invalidRegexClearsResultsAndZeroWidthMatchesAdvance() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let search = workspace.search
    workspace.editor.load("ab ab")
    search.show()
    search.query = "ab"
    search.options.regex = true
    search.query = "("
    search.refresh()
    #expect(search.patternError != nil)
    #expect(search.matches.isEmpty)
    search.replacement = "!"
    search.replace(all: true)
    #expect(workspace.editor.string == "ab ab")
    search.query = "(?=ab)"
    search.refresh()
    #expect(search.patternError == nil)
    search.replace()
    #expect(workspace.editor.string == "!ab ab")
    #expect(search.index == 1)
    search.replace(all: true)
    #expect(workspace.editor.string == "!!ab !ab")
}

@Test @MainActor func searchSelectionTracksReplacementAndUndo() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let editor = workspace.editor
    let window = NSWindow(contentRect: editor.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = editor
    let search = workspace.search
    let original = "🌙 foo Foo foo foo"
    editor.load(original)
    editor.setSelectedRange(NSRange(location: 7, length: 7))
    search.show()
    search.options.inSelection = true
    search.query = "foo"
    search.refresh()
    #expect(search.matches.count == 2)
    search.replacement = "foobar"
    search.replace()
    #expect(search.matches.count == 2)
    search.replacement = "x"
    search.replace(all: true)
    #expect(editor.string == "🌙 foo xbar x foo")
    #expect(search.matches.isEmpty)
    let undo = try #require(editor.undoManager)
    undo.undo()
    search.refresh()
    #expect(search.matches.count == 2)
    search.options.inSelection = false
    #expect(search.matches.count == 4)
    search.close()
}

@Test @MainActor func selectionEdgesDoNotSplitWordsOrLeakAfterDeletion() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let editor = workspace.editor
    let search = workspace.search
    editor.load("scat cat cats")
    search.show()
    editor.setSelectedRange(NSRange(location: 1, length: 11))
    #expect(search.hasSelection)
    search.options = EditorSearchOptions(wholeWord: true, inSelection: true)
    search.query = "cat"
    search.refresh()
    #expect(search.matches == [NSRange(location: 5, length: 3)])
    search.options.wholeWord = false
    search.query = "cat cat cat"
    search.replace(all: true)
    #expect(editor.string == "ss")
    search.query = "s"
    #expect(search.matches.isEmpty)
    search.close()
    #expect(!search.options.inSelection)
}

@Test @MainActor func selectionMovesWithEditsBeforeItAndExcludesAdjacentReplacements() throws {
    let (workspace, cleanup) = try makeSearchWorkspace()
    defer { cleanup() }
    let editor = workspace.editor
    let search = workspace.search
    editor.load("a cat!")
    editor.setSelectedRange(NSRange(location: 2, length: 3))
    search.show()
    search.options.inSelection = true
    editor.insertText("🌙", replacementRange: NSRange(location: 0, length: 1))
    editor.insertText("cat", replacementRange: NSRange(location: 6, length: 1))
    search.refresh()
    #expect(search.matches == [NSRange(location: 3, length: 3)])
    search.replacement = "dog"
    search.replace(all: true)
    #expect(editor.string == "🌙 dogcat")
}

@Test @MainActor func findFlagsPersistWithoutSelectionAndResetInOpenEditors() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let preferences = EditorPreferences(defaults: defaults)
        let workspace = ScriptWorkspace(preferences: preferences)
        workspace.editor.load("item ITEM")
        workspace.editor.setSelectedRange(NSRange(location: 0, length: 4))
        let search = workspace.search
        search.show()
        search.options = EditorSearchOptions(matchCase: true, wholeWord: true, regex: true, inSelection: true)
        let restored = ScriptWorkspace(preferences: EditorPreferences(defaults: defaults))
        #expect(restored.search.options == EditorSearchOptions(matchCase: true, wholeWord: true, regex: true))
        #expect(restored.search.query.isEmpty)
        search.options.inSelection = false
        #expect(search.matches.count == 1)
        preferences.reset()
        #expect(search.options == EditorSearchOptions())
        #expect(search.matches.count == 2)
        #expect(EditorPreferences(defaults: defaults).findOptions.value == EditorSearchOptions())
    }
}
