import AppKit
import Testing

@testable import Enso

@Test @MainActor func appMenuCommandsAndValidation() throws {
    _ = NSApplication.shared
    let delegate = EnsoDelegate()
    let menu = AppMenu(delegate: delegate).main
    #expect(menu.items.map(\.title) == ["Enso", "File", "Edit", "View", "Window", "Help"])
    let enso = try #require(menu.item(withTitle: "Enso")?.submenu)
    #expect(enso.item(withTitle: "Settings…")?.target === delegate)
    #expect(enso.item(withTitle: "Settings…")?.keyEquivalent == ",")
    #expect(enso.item(withTitle: "Quit Enso")?.action == #selector(NSApplication.terminate(_:)))
    let file = try #require(menu.item(withTitle: "File")?.submenu)
    let edit = try #require(menu.item(withTitle: "Edit")?.submenu)
    let save = try #require(file.item(withTitle: "Save"))
    let execute = try #require(file.item(withTitle: "Execute Script"))
    #expect(execute.keyEquivalent == "\r")
    #expect(execute.keyEquivalentModifierMask == .command)
    let copy = try #require(file.item(withTitle: "Save a Copy…"))
    let next = try #require(edit.item(withTitle: "Find Next"))
    #expect(copy.keyEquivalent == "S")
    #expect(copy.keyEquivalentModifierMask == [.command, .shift])
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { window.close() }
    #expect(window.validateMenuItem(save))
    #expect(window.validateMenuItem(execute))
    #expect(!window.validateMenuItem(next))
    workspace.editor.load("abc abc")
    workspace.search.show()
    workspace.search.query = "abc"
    #expect(window.validateMenuItem(next))
    let nextAction = try #require(next.action)
    #expect(NSApp.sendAction(nextAction, to: window, from: next))
    #expect(workspace.search.index == 1)
    let copyAction = try #require(copy.action)
    #expect(NSApp.sendAction(copyAction, to: window, from: copy))
    #expect(workspace.naming == .copy)
    #expect(!window.validateMenuItem(save))
    #expect(!window.validateMenuItem(execute))
    // Keep the window delegate alive until deferred window.close().
    withExtendedLifetime(controller) {}
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func nativeMenuRoutesEditorShortcuts() async throws {
    let app = NSApplication.shared
    let previous = app.mainMenu
    let policy = app.activationPolicy()
    let delegate = EnsoDelegate()
    let previousServices = app.servicesMenu
    let previousWindows = app.windowsMenu
    let previousHelp = app.helpMenu
    let menus = AppMenu(delegate: delegate)
    menus.install(on: app)
    let menu = menus.main
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer {
        window.close()
        app.mainMenu = previous
        app.servicesMenu = previousServices
        app.windowsMenu = previousWindows
        app.helpMenu = previousHelp
        app.setActivationPolicy(policy)
    }
    controller.focusEditor()
    app.activate(ignoringOtherApps: true)
    try await waitUntil {
        while let event = app.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) {
            app.sendEvent(event)
        }
        return window.isKeyWindow
    }
    try #require(window.isKeyWindow)
    func send(_ key: String, _ code: UInt16, shift: Bool = false) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: shift ? [.command, .shift] : .command,
            timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
            charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        menu.update()
        try #require(menu.performKeyEquivalent(with: event))
    }
    workspace.editor.load("abc")
    try send("a", 0)
    #expect(workspace.editor.selectedRange().length == 3)
    workspace.editor.insertText("xyz", replacementRange: workspace.editor.selectedRange())
    workspace.editor.breakUndoCoalescing()
    try send("z", 6)
    #expect(workspace.editor.string == "abc")
    try send("Z", 6, shift: true)
    #expect(workspace.editor.string == "xyz")
    try send("f", 3)
    #expect(workspace.search.isVisible)
    workspace.search.query = "xyz"
    window.layoutIfNeeded()
    func findField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.stringValue == "xyz" { return field }
        return view.subviews.lazy.compactMap { findField(in: $0) }.first
    }
    let content = try #require(window.contentView)
    let input = try #require(findField(in: content))
    try #require(window.makeFirstResponder(input))
    let field = try #require(window.firstResponder as? NSTextView)
    try #require(field.isFieldEditor)
    field.setSelectedRange(NSRange(location: 0, length: 0))
    try send("a", 0)
    #expect(field.selectedRange() == NSRange(location: 0, length: 3))
    #expect(workspace.editor.selectedRange().length == 0)
    try send("g", 5)
    #expect(!workspace.search.isPending)
    try send("S", 1, shift: true)
    #expect(workspace.naming == .copy)
    workspace.cancelNaming()
    try send("s", 1)
    #expect(workspace.naming == .save)
    workspace.cancelNaming()
    try send(",", 43)
    let settings = try #require(app.windows.first { $0 is SettingsStyledWindow && $0.isVisible })
    defer { settings.close() }
    try send("w", 13)
    #expect(!settings.isVisible)
    // Keep the window delegate and menu target alive until cleanup.
    withExtendedLifetime((controller, delegate)) {}
}
