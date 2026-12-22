import AppKit
import Testing

@testable import Enso

@Test @MainActor func resetAllReportsFailuresAndCompletesIndependentResets() throws {
    let app = NSApplication.shared
    let appearance = app.appearance
    defer { app.appearance = appearance }
    try withTemporaryDefaults { defaults in
        let registrar = TestRegistrar()
        registrar.conflict = true
        let shortcuts = ShortcutStore(defaults: defaults, registrar: registrar)
        defer { shortcuts.shutdown() }
        let preferences = Preferences(defaults: defaults)
        let editor = EditorPreferences(defaults: defaults)
        preferences.startHidden = true
        preferences.accent = .pink
        preferences.disableAnimations = true
        editor.options.fontSize = 21
        editor.saveFindOptions(EditorSearchOptions(regex: true))
        var updatesReset = false
        let actions = SettingsActions(
            preferences: preferences, editor: editor, shortcuts: shortcuts,
            disableLogin: { "Login failed" }, resetUpdates: { updatesReset = true })
        let failure = actions.resetAll()
        let conflict = try #require(shortcuts.message)
        #expect(failure == conflict + "\nLogin failed")
        #expect(updatesReset)
        #expect(!preferences.startHidden && !preferences.disableAnimations)
        #expect(preferences.accent == .system)
        #expect(editor.options == EditorOptions())
        #expect(editor.findOptions.value == EditorSearchOptions())
    }
}

@Test @MainActor func unrelatedWindowDoesNotStopSettingsRecording() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let shortcuts = ShortcutStore(defaults: defaults, registrar: TestRegistrar())
        let settings = SettingsWindow(environment: AppEnvironment(defaults: defaults, shortcuts: shortcuts))
        defer { settings.window.close() }
        shortcuts.record()
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: NSWindow())
        #expect(shortcuts.recording)
        settings.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: settings.window))
        #expect(!shortcuts.recording)
    }
}
