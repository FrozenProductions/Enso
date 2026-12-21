import AppKit
import Testing

@testable import Enso

@Test @MainActor func settingsPersistAndResetWithinTheirPanes() throws {
    let app = NSApplication.shared
    let original = app.appearance
    defer { app.appearance = original }
    try withTemporaryDefaults { defaults in
        let preferences = Preferences(wheelStartDefaults: defaults)
        let editor = EditorPreferences(defaults: defaults)
        editor.options.closeAfterSaving = false
        preferences.theme = .dark
        preferences.accent = .purple
        preferences.startHidden = true
        preferences.wheelStartScreen = .scriptList
        preferences.disableAnimations = true

        let restored = Preferences(wheelStartDefaults: defaults)
        #expect(restored.theme == .dark)
        #expect(app.appearance?.name == .darkAqua)
        #expect(restored.accent == .purple)
        #expect(restored.startHidden)
        #expect(restored.wheelStartScreen == .scriptList)

        restored.resetAppearance()
        #expect(app.appearance == nil)
        #expect(restored.accent == .system)
        #expect(restored.disableAnimations)
        #expect(restored.startHidden)

        restored.accent = .pink
        restored.resetStartup()
        #expect(!restored.startHidden)
        #expect(restored.wheelStartScreen == .scriptList)

        restored.resetGeneral()
        let saved = Preferences(wheelStartDefaults: defaults)
        #expect(saved.wheelStartScreen == .home)
        #expect(!saved.disableAnimations)
        #expect(saved.accent == .pink)
        #expect(!EditorPreferences(defaults: defaults).options.closeAfterSaving)
    }
}
