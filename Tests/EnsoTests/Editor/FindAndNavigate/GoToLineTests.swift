import AppKit
import Testing

@testable import Enso

@Test @MainActor func switchingToFindKeepsMatchCountDuringFocus() async throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    let search = workspace.search
    workspace.editor.load(String(repeating: "call\n", count: 62))
    search.query = "all"
    workspace.goToLine.show()
    window.layoutIfNeeded()
    try await waitUntil {
        window.layoutIfNeeded()
        return (window.firstResponder as? NSTextView)?.isFieldEditor == true
    }
    try #require((window.firstResponder as? NSTextView)?.isFieldEditor == true)
    let find = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "f",
        charactersIgnoringModifiers: "f", isARepeat: false, keyCode: 3))
    window.sendEvent(find)
    try await waitUntil {
        window.layoutIfNeeded()
        guard let field = window.firstResponder as? NSTextView else { return false }
        return field.isFieldEditor && field.string == "all" && !search.isPending && search.matches.count == 62
    }
    let field = try #require(window.firstResponder as? NSTextView)
    #expect(!search.isPending)
    #expect(search.matches.count == 62)
    try #require(field.isFieldEditor && field.string == "all")
    await Task.yield()
    #expect(!search.isPending)
    #expect(search.matches.count == 62)
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}

@Test @MainActor func goToLineUsesLogicalLinesAndCharacterColumns() {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
    let destination = workspace.goToLine
    let editor = workspace.editor
    let original = "one\r\n🌙e\u{301}x\n"
    editor.load(original)
    for (query, offset) in [("2", 5), ("2:2", 7), ("2:3", 9), ("2:4", 10), ("3", 11), ("1", 0)] {
        destination.show()
        destination.query = query
        destination.submit()
        #expect(!destination.isVisible)
        #expect(editor.selectedRange() == NSRange(location: offset, length: 0))
    }

    let selection = NSRange(location: 1, length: 2)
    editor.setSelectedRange(selection)
    destination.show()
    for query in ["", "0", "4", "1:0", "2:5", "2:", "1:2:3", "abc", "3:2"] {
        destination.query = query
        #expect(destination.invalidAttempts == 0)
        destination.submit()
        #expect(destination.isVisible && destination.invalidAttempts == 1)
        #expect(editor.selectedRange() == selection)
    }
    destination.submit()
    #expect(destination.invalidAttempts == 2)
    #expect(editor.string == original)
}

@Test @MainActor func goToLineShortcutNavigatesAndReturnsFocus() async throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    let editor = workspace.editor
    editor.load(String(repeating: "text\n", count: 200))
    workspace.focus()
    func send(_ key: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        window.sendEvent(event)
        window.layoutIfNeeded()
    }
    try send("p", 35, .command)
    try await waitUntil {
        window.layoutIfNeeded()
        return (window.firstResponder as? NSTextView)?.isFieldEditor == true
    }
    let field = try #require(window.firstResponder as? NSTextView)
    try #require(field.isFieldEditor)
    field.insertText("200:3", replacementRange: field.selectedRange())
    try send("\r", 36)
    #expect(!workspace.goToLine.isVisible)
    #expect(window.firstResponder === editor)
    #expect(editor.selectedRange() == NSRange(location: 997, length: 0))
    #expect(editor.visibleRect.minY > 0)
    #expect(!window.isDocumentEdited)

    try send("f", 3, .command)
    try send("p", 35, .command)
    #expect(workspace.goToLine.isVisible && !workspace.search.isVisible)
    try send("\u{1B}", 53)
    #expect(!workspace.goToLine.isVisible)
    #expect(window.firstResponder === editor)
    #expect(editor.selectedRange().location == 997)
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}
