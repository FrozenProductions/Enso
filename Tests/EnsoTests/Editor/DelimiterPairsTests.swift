import AppKit
import Testing

@testable import Enso

@Test @MainActor func typingPairsWrapsSkipsAndDeletes() throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let editor = workspace.editor
    let window = try #require(workspace.window)
    defer { window.close() }
    workspace.focus()
    func typeKey(_ key: String, code: UInt16) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        window.sendEvent(event)
    }

    editor.load("🌙")
    editor.selectAll(nil)
    try typeKey("(", code: 25)
    #expect(editor.string == "(🌙)")
    #expect(editor.selectedRange() == NSRange(location: 1, length: 2))
    #expect(window.isDocumentEdited)
    let undo = try #require(editor.undoManager)
    undo.undo()
    #expect(editor.string == "🌙")

    editor.load("")
    try typeKey("`", code: 50)
    try typeKey("{", code: 33)
    try typeKey("[", code: 33)
    #expect(editor.string == "`{[]}`")
    editor.deleteBackward(nil)
    #expect(editor.string == "`{}`")
    try typeKey("}", code: 30)
    try typeKey("`", code: 50)
    #expect(editor.string == "`{}`")
    #expect(editor.selectedRange().location == 4)

    editor.load("")
    try typeKey("\"", code: 39)
    try typeKey("'", code: 39)
    #expect(editor.string == "\"'\"")
    try typeKey("\"", code: 39)
    #expect(editor.selectedRange().location == 3)

    editor.load("\"\\\"")
    editor.setSelectedRange(NSRange(location: 2, length: 0))
    try typeKey("\"", code: 39)
    #expect(editor.string == "\"\\\"\"")
    editor.deleteBackward(nil)
    #expect(editor.string == "\"\\\"")

    editor.load("")
    for key in ["[", "[", "]", "]"] {
        try typeKey(key, code: key == "[" ? 33 : 30)
    }
    #expect(editor.string == "[[]]")
    #expect(editor.selectedRange().location == 4)

    editor.load("-- ")
    editor.setSelectedRange(NSRange(location: 3, length: 0))
    try typeKey("'", code: 39)
    #expect(editor.string == "-- '")
    for prefix in ["--[=[\n", "[[\n", "local x = \"abc\\\n"] {
        editor.load(prefix)
        editor.setSelectedRange(NSRange(location: prefix.utf16.count, length: 0))
        #expect(!editor.handleDelimiter("("))
    }
    editor.load("--[[\n]]")
    editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
    #expect(editor.handleDelimiter("("))
    #expect(editor.string == "--[[\n]]()")
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}
