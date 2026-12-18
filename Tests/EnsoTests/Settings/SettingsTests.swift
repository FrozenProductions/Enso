import AppKit
import Luminare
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

@Test @MainActor func settingsHeaderDragRegionExcludesWindowControlsAndBody() throws {
    _ = NSApplication.shared
    let settings = SettingsWindow()
    let window = try #require(settings.window as? SettingsStyledWindow)
    #expect(!window.isMovableByWindowBackground)
    let content = try #require(window.contentView)
    let header = EnvironmentValues().luminareTitleBarHeight
    func location(_ distanceFromTop: CGFloat) -> NSPoint {
        let y = content.isFlipped ? content.bounds.minY + distanceFromTop : content.bounds.maxY - distanceFromTop
        return content.convert(NSPoint(x: content.bounds.midX, y: y), to: nil)
    }

    #expect(window.isHeaderDragLocation(location(header / 2)))
    #expect(!window.isHeaderDragLocation(location(header + 10)))

    for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        let button = try #require(window.standardWindowButton(type))
        let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        #expect(!window.isHeaderDragLocation(button.convert(center, to: nil)))
    }
}

// Run with ENSO_WINDOW_TESTS=1 swift test in a graphical macOS session.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func closingSettingsReturnsToWheelWithoutReplacingAnOpenPanel() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        let preferences = Preferences(wheelStartDefaults: defaults)
        let settings = SettingsWindow(preferences: preferences)
        let panel = WheelPanel()
        defer {
            panel.orderOut(nil)
            settings.window.close()
        }
        @MainActor
        func closeSettings(checkFocusTransfer: Bool = false) async {
            settings.window.close()
            if checkFocusTransfer {
                panel.resignKey()
                #expect(panel.isOpen)
                #expect(!panel.ignoresMouseEvents)
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        panel.present(startingAt: .home) { _ in }
        settings.present(from: panel)
        panel.orderOut(nil)
        await closeSettings()
        #expect(panel.isOpen)

        settings.present(from: panel)
        panel.present(startingAt: .home) { _ in }
        let content = try #require(panel.contentView)
        await closeSettings(checkFocusTransfer: true)
        #expect(panel.isOpen)
        #expect(panel.contentView === content)
        #expect(!panel.ignoresMouseEvents)

        settings.present(from: panel)
        panel.present(startingAt: .home) { _ in }
        // Let the entrance finish, then simulate losing focus to the Settings close button.
        try await Task.sleep(for: .milliseconds(600))
        let beforeDismissal = panel.contentView
        panel.dismiss()
        let wasCollapsing = panel.isVisible
        await closeSettings()
        try await waitUntil { panel.isOpen && !panel.ignoresMouseEvents }
        #expect(panel.isOpen)
        #expect(!panel.ignoresMouseEvents)
        if wasCollapsing { #expect(panel.contentView === beforeDismissal) }

        settings.present(from: panel)
        panel.present(startingAt: .home) { _ in }
        panel.orderOut(nil)
        await closeSettings()
        #expect(panel.isOpen)

        preferences.returnAfterSettings = false
        settings.present(from: panel)
        panel.orderOut(nil)
        await closeSettings()
        #expect(!panel.isOpen)
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func reopenSettings() throws {
    _ = NSApplication.shared
    let settings = SettingsWindow()
    let panel = WheelPanel()
    defer {
        panel.orderOut(nil)
        settings.window.close()
    }
    #expect(settings.window.collectionBehavior.contains(.moveToActiveSpace))
    #expect(settings.window.collectionBehavior.contains(.fullScreenAuxiliary))
    for _ in 0..<2 {
        panel.present(startingAt: .home) { option in
            if option == .settings { settings.present() }
        }
        let location = CGPoint(x: panel.frame.width / 4, y: panel.frame.height / 2)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let click = try #require(
                NSEvent.mouseEvent(
                    with: type, location: location, modifierFlags: [], timestamp: 0,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            panel.sendEvent(click)
        }
        #expect(settings.window.isVisible)
        settings.window.close()
        #expect(!settings.window.isVisible)
    }
}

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
