import AppKit
import Testing

@testable import Enso

@Test @MainActor func lineCommandsFollowSelectionAndUndo() throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let editor = workspace.editor
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    workspace.focus()
    let undo = try #require(editor.undoManager)
    func send(_ key: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        if flags == .option {
            window.sendEvent(event)
        } else {
            #expect(window.performKeyEquivalent(with: event))
        }
    }

    let original = "  🌙\r\n\tb\r\nend"
    editor.load(original)
    editor.setSelectedRange(NSRange(location: 2, length: 5))
    try send("l", 37, .command)
    #expect(editor.selectedRange() == NSRange(location: 0, length: 10))
    try send("/", 44, .command)
    #expect(editor.string == "  -- 🌙\r\n\t-- b\r\nend")
    #expect(window.isDocumentEdited)
    try send("/", 44, .command)
    #expect(editor.string == original)
    #expect(editor.selectedRange() == NSRange(location: 0, length: 10))

    editor.load(original)
    editor.setSelectedRange(NSRange(location: 0, length: 10))
    try send("\u{F700}", 126, .option)
    #expect(editor.string == original)
    try send("\u{F701}", 125, .option)
    #expect(editor.string == "end\r\n  🌙\r\n\tb")
    #expect(editor.selectedRange() == NSRange(location: 5, length: 8))
    try send("\u{F701}", 125, .option)
    #expect(editor.string == "end\r\n  🌙\r\n\tb")
    try send("\u{F700}", 126, .option)
    #expect(editor.string == original)

    editor.load(original)
    editor.setSelectedRange(NSRange(location: 11, length: 0))
    try send("D", 2, [.command, .shift])
    #expect(editor.string == original + "\r\nend")
    #expect(editor.selectedRange() == NSRange(location: 16, length: 0))
    undo.undo()
    #expect(editor.string == original)

    editor.load(original + "\r\nend")
    editor.setSelectedRange(NSRange(location: 16, length: 0))
    try send("K", 40, [.command, .shift])
    #expect(editor.string == original)
    undo.undo()
    #expect(editor.string == original + "\r\nend")
    editor.load(original)
    editor.selectAll(nil)
    try send("D", 2, [.command, .shift])
    #expect(editor.string == original + "\r\n" + original)
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}
