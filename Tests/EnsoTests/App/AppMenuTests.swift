import AppKit
import Testing

@testable import Enso

@Test @MainActor func appMenuCommandsAndValidation() throws {
    _ = NSApplication.shared
    let delegate = EnsoDelegate()
    let menu = AppMenu(delegate: delegate).main

    let file = try #require(menu.item(withTitle: "File")?.submenu)
    let edit = try #require(menu.item(withTitle: "Edit")?.submenu)
    let save = try #require(file.item(withTitle: "Save"))
    let execute = try #require(file.item(withTitle: "Execute Script"))
    let copy = try #require(file.item(withTitle: "Save a Copy…"))
    let next = try #require(edit.item(withTitle: "Find Next"))

    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer { withExtendedLifetime(controller) { window.close() } }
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
}
