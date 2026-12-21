import AppKit
import Testing

@testable import Enso

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func dockPresenceTracksEditorAndSettings() throws {
    let app = NSApplication.shared
    let original = app.activationPolicy()
    let settings = SettingsWindow()
    let editor = EditorWindow(wheel: WheelPanel())
    let script = try #require(editor.workspace.window as? ScriptWindow)
    defer {
        settings.window.close()
        script.close()
        app.setActivationPolicy(original)
    }
    try #require(original == .accessory || app.setActivationPolicy(.accessory))
    settings.present()
    #expect(app.activationPolicy() == .regular)
    settings.present()
    editor.focusEditor()
    script.miniaturize(nil)
    settings.window.close()
    #expect(app.activationPolicy() == .regular)
    #expect(EnsoDelegate().applicationShouldHandleReopen(app, hasVisibleWindows: true))
    script.close()
    #expect(app.activationPolicy() == .accessory)
    editor.focusEditor()
    #expect(app.activationPolicy() == .regular)
    settings.present()
    script.close()
    #expect(app.activationPolicy() == .regular)
    settings.window.close()
    #expect(app.activationPolicy() == .accessory)
    #expect(!EnsoWindow.hasOpenWindows)
}
