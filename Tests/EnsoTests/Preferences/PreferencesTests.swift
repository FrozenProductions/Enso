import AppKit
import SwiftUI
import Testing

@testable import Enso

@Test @MainActor func accentDefaultsToMacOSAndPersistsIndependentlyOfTheme() throws {
    try withTemporaryDefaults { defaults in
        let preferences = Preferences(wheelStartDefaults: defaults)
        #expect(preferences.accent == .system)
        #expect(preferences.accent.color == Color(nsColor: .controlAccentColor))
        preferences.accent = .purple
        let restored = Preferences(wheelStartDefaults: defaults)
        #expect(restored.accent == .purple)
        #expect(restored.theme == .auto)
        restored.accent = .system
        #expect(Preferences(wheelStartDefaults: defaults).accent == .system)
    }
}

@Test @MainActor func appThemeFollowsSystemByDefaultAndPersistsOverrides() throws {
    let app = NSApplication.shared
    let original = app.appearance
    defer { app.appearance = original }
    try withTemporaryDefaults { defaults in
        let preferences = Preferences(wheelStartDefaults: defaults)
        #expect(preferences.theme == .auto)
        preferences.theme = .dark
        #expect(app.appearance?.name == .darkAqua)
        #expect(Preferences(wheelStartDefaults: defaults).theme == .dark)
        preferences.theme = .light
        #expect(app.appearance?.name == .aqua)
        preferences.theme = .auto
        #expect(app.appearance == nil)
        #expect(Preferences(wheelStartDefaults: defaults).theme == .auto)
    }
}
