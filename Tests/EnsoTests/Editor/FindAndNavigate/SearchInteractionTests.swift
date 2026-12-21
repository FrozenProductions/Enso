import AppKit
import Testing

@testable import Enso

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
