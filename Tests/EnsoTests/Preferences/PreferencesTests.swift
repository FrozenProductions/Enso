import AppKit
import Testing

@testable import Enso

@Test @MainActor func settingsPersistAndResetWithinTheirPanes() throws {
    let app = NSApplication.shared
    let original = app.appearance
    defer { app.appearance = original }
    try withTemporaryDefaults { defaults in
        let preferences = Preferences(defaults: defaults)
        let editor = EditorPreferences(defaults: defaults)
        editor.options.closeAfterSaving = false
        preferences.theme = .dark
        preferences.accent = .purple
        preferences.startHidden = true
        preferences.wheelStartScreen = .scriptList
        preferences.highlightIntensity = 0.8
        preferences.instantKeyboardFocus = true
        preferences.disableAnimations = true
        #expect(defaults.double(forKey: "highlightIntensity") == 0.8)
        #expect(defaults.bool(forKey: "instantKeyboardFocus"))
        #expect(defaults.bool(forKey: "disableAnimations"))

        let restored = Preferences(defaults: defaults)
        #expect(restored.theme == .dark)
        #expect(app.appearance?.name == .darkAqua)
        #expect(restored.accent == .purple)
        #expect(restored.startHidden)
        #expect(restored.wheelStartScreen == .scriptList)

        restored.resetAppearance()
        #expect(app.appearance == nil)
        #expect(restored.accent == .system)
        #expect(restored.highlightIntensity == 0.52)
        #expect(restored.instantKeyboardFocus)
        #expect(restored.disableAnimations)
        #expect(restored.startHidden)

        restored.accent = .pink
        restored.resetStartup()
        #expect(!restored.startHidden)
        #expect(restored.wheelStartScreen == .scriptList)

        restored.resetGeneral()
        let saved = Preferences(defaults: defaults)
        #expect(saved.wheelStartScreen == .home)
        #expect(!saved.instantKeyboardFocus)
        #expect(!saved.disableAnimations)
        #expect(saved.accent == .pink)
        #expect(!EditorPreferences(defaults: defaults).options.closeAfterSaving)
    }
}

@Test @MainActor func orbitImportMatchesTheLastLegacySchema() throws {
    // Pin the persisted names independently of the current Swift property names.
    let orbitKeys: Set<String> = [
        "appAccent", "appTheme", "startHidden", "returnAfterSettings", "wheelStartScreen",
        "wheelPosition", "wheelSize", "glassDimming", "selectionOpacity", "showLabels",
        "zoomIcons", "wheelHapticFeedback", "animationDuration", "editorOptions",
    ]
    let keys = AppPreferenceKey.allCases.map(\.rawValue)
    #expect(Set(keys).count == keys.count)
    #expect(Set(AppPreferenceKey.allCases.filter(\.wasStoredInOrbit).map(\.rawValue)) == orbitKeys)

    try withTemporaryDefaults { defaults in
        let legacy = "EnsoTests." + UUID().uuidString
        defer { defaults.removePersistentDomain(forName: legacy) }
        defaults.setPersistentDomain(Dictionary(uniqueKeysWithValues: keys.map { ($0, true) }), forName: legacy)
        defaults.set(false, forKey: "startHidden")
        LegacyPreferences.migrate(in: defaults, from: legacy)
        #expect(!defaults.bool(forKey: "startHidden"))
        for key in keys where key != "startHidden" {
            #expect((defaults.object(forKey: key) != nil) == orbitKeys.contains(key))
        }
        defaults.removeObject(forKey: "appTheme")
        LegacyPreferences.migrate(in: defaults, from: legacy)
        #expect(defaults.object(forKey: "appTheme") == nil)
    }
}
