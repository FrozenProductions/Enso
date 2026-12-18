import AppKit
import Testing

@testable import Enso

@Test @MainActor func searchUsesLiteralUTF16RangesAndWraps() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func replaceCurrentAdvancesAndSupportsDeletion() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func editorSearchShortcuts() async throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    workspace.editor.load("abc abc")
    func send(_ key: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        window.sendEvent(event)
        window.layoutIfNeeded()
    }
    window.layoutIfNeeded()
    workspace.focus()
    try send("f", 3, .command)
    try await waitUntil {
        window.layoutIfNeeded()
        return (window.firstResponder as? NSTextView)?.isFieldEditor == true
    }
    let field = try #require(window.firstResponder as? NSTextView)
    try #require(field.isFieldEditor)
    #expect(workspace.search.isVisible && !workspace.search.isReplacing)
    field.insertText("abc", replacementRange: field.selectedRange())
    window.layoutIfNeeded()
    #expect(workspace.search.query == "abc")
    #expect(workspace.search.index == 0)
    try send("\r", 36, [])
    #expect(workspace.search.index == 1)
    try send("\r", 36, .shift)
    #expect(workspace.search.index == 0)
    field.insertText("draft", replacementRange: NSRange(location: 0, length: 3))
    try send("\u{f700}", 126, [.function, .numericPad])
    #expect(workspace.search.query == "abc")
    #expect(field.string == "abc")
    try send("\u{f701}", 125, [.function, .numericPad])
    #expect(workspace.search.query == "draft")
    #expect(field.string == "draft")
    try send("\u{f700}", 126, [.function, .numericPad])
    try send("f", 3, [.command, .option])
    #expect(workspace.search.isReplacing && workspace.search.query == "abc")
    try send("g", 5, .command)
    #expect(workspace.search.index == 1)
    workspace.search.replacement = "xyz"
    try send("f", 3, [.command, .option])
    #expect(workspace.search.isVisible && !workspace.search.isReplacing)
    #expect(workspace.search.index == 1 && workspace.search.query == "abc")
    try send("f", 3, [.command, .option])
    #expect(workspace.search.isReplacing && workspace.search.replacement == "xyz")
    try send("G", 5, [.command, .shift])
    #expect(workspace.search.index == 0)
    try send("f", 3, .command)
    #expect(!workspace.search.isVisible)
    #expect(window.firstResponder === workspace.editor)
    try send("f", 3, [.command, .option])
    #expect(workspace.search.isVisible && workspace.search.isReplacing)
    try send("\u{1B}", 53, [])
    #expect(!workspace.search.isVisible)
    #expect(window.firstResponder === workspace.editor)
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}

@Test @MainActor func findHistoryRecallsDistinctQueriesAndRestoresDraft() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
    let search = workspace.search
    for query in ["a", "b", "a", ""] {
        search.show()
        search.query = query
        search.close()
    }
    search.show()
    search.query = "draft"
    search.recall(older: true)
    #expect(search.query == "a")
    search.recall(older: true)
    search.recall(older: true)
    #expect(search.query == "b")
    search.recall(older: false)
    #expect(search.query == "a")
    search.recall(older: false)
    #expect(search.query == "draft")
    search.recall(older: true)
    search.query = "edited"
    search.recall(older: false)
    #expect(search.query == "edited")
    search.close()
    search.show()
    search.recall(older: true)
    #expect(search.query == "a")
}

@Test @MainActor func selectAllFollowsFocusedSearchField() throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    workspace.editor.load("abc abc")
    let menu = AppMenu(delegate: EnsoDelegate()).main
    let selectAll = try #require(menu.item(withTitle: "Edit")?.submenu?.item(withTitle: "Select All"))
    #expect(selectAll.target == nil)
    #expect(selectAll.keyEquivalent == "a")
    #expect(selectAll.keyEquivalentModifierMask == .command)
    let action = try #require(selectAll.action)
    workspace.search.show(replacing: true)
    workspace.search.query = "abc"
    workspace.search.replacement = "new text"
    window.layoutIfNeeded()
    func textFields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { textFields(in: $0) }
    }
    let content = try #require(window.contentView)
    for value in [workspace.search.query, workspace.search.replacement] {
        let input = try #require(textFields(in: content).first { $0.stringValue == value })
        try #require(window.makeFirstResponder(input))
        let field = try #require(input.currentEditor() as? NSTextView)
        field.setSelectedRange(NSRange(location: 1, length: 0))
        #expect(NSApp.sendAction(action, to: window.firstResponder, from: selectAll))
        #expect(field.selectedRange() == NSRange(location: 0, length: value.utf16.count))
        #expect(workspace.editor.selectedRange().length == 0)
    }
    try #require(window.makeFirstResponder(workspace.editor))
    #expect(NSApp.sendAction(action, to: window.firstResponder, from: selectAll))
    #expect(workspace.editor.selectedRange() == NSRange(location: 0, length: 7))
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}

@Test @MainActor func wholeWordUsesIdentifierBoundariesAndLiteralReplacement() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func regexCapturesUseTheOriginalMatchForSingleAndAll() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func invalidRegexClearsResultsAndZeroWidthMatchesAdvance() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func selectionEdgesDoNotSplitWordsOrLeakAfterDeletion() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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

@Test @MainActor func selectionMovesWithEditsBeforeItAndExcludesAdjacentReplacements() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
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
