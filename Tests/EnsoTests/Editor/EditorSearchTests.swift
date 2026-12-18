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
    for _ in 0..<20 {
        if let text = window.firstResponder as? NSTextView, text.isFieldEditor { break }
        try await Task.sleep(for: .milliseconds(10))
        window.layoutIfNeeded()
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
    withExtendedLifetime(controller) {}
}

@Test @MainActor func selectAllFollowsFocusedSearchField() throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    workspace.editor.load("abc abc")
    workspace.search.show(replacing: true)
    workspace.search.query = "abc"
    workspace.search.replacement = "new text"
    window.layoutIfNeeded()
    let event = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "a",
        charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0))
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
        #expect(window.performKeyEquivalent(with: event))
        #expect(field.selectedRange() == NSRange(location: 0, length: value.utf16.count))
        #expect(workspace.editor.selectedRange().length == 0)
    }
    try #require(window.makeFirstResponder(workspace.editor))
    #expect(window.performKeyEquivalent(with: event))
    #expect(workspace.editor.selectedRange() == NSRange(location: 0, length: 7))
    withExtendedLifetime(controller) {}
}
