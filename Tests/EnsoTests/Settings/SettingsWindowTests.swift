import AppKit
import Luminare
import SwiftUI
import Testing

@testable import Enso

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

@Test @MainActor func settingsSidebarListsAllPanesInOrder() {
    #expect(SettingsView.Pane.allCases.map(\.title) == [
        "General", "Appearance", "Shortcut & Startup", "Editor", "About",
    ])
}

@Test @MainActor func settingsResetsStayWithinTheirPanes() throws {
    let app = NSApplication.shared
    let original = app.appearance
    defer { app.appearance = original }
    try withTemporaryDefaults { defaults in
        let preferences = Preferences(wheelStartDefaults: defaults)
        let editor = EditorPreferences(defaults: defaults)
        editor.options.closeAfterSaving = false
        preferences.theme = .dark
        preferences.accent = .purple
        preferences.glassDimming = 0.4
        preferences.opacity = 0.5
        preferences.startHidden = true
        preferences.wheelStartScreen = .scriptList
        preferences.returnAfterSettings = false
        preferences.wheelPosition = .cursor
        preferences.size = 480
        preferences.labels = false
        preferences.zoom = false
        preferences.hapticFeedback = true
        preferences.instantKeyboardFocus = true
        preferences.duration = 0

        preferences.resetStartup()
        #expect(!preferences.startHidden)
        #expect(preferences.theme == .dark)
        #expect(preferences.wheelStartScreen == .scriptList)

        preferences.startHidden = true
        preferences.resetAppearance()
        #expect(preferences.theme == .auto)
        #expect(preferences.accent == .system)
        #expect(preferences.glassDimming == 0.65)
        #expect(preferences.opacity == 0.72)
        #expect(preferences.startHidden)
        #expect(preferences.size == 480)
        #expect(preferences.wheelPosition == .cursor)
        #expect(!preferences.returnAfterSettings)

        preferences.accent = .pink
        preferences.glassDimming = 0.3
        preferences.resetGeneral()
        let restored = Preferences(wheelStartDefaults: defaults)
        #expect(restored.wheelStartScreen == .home)
        #expect(restored.returnAfterSettings)
        #expect(restored.wheelPosition == .center)
        #expect(restored.size == Double(WheelGeometry.diameter))
        #expect(restored.labels)
        #expect(restored.zoom)
        #expect(!restored.hapticFeedback)
        #expect(!restored.instantKeyboardFocus)
        #expect(restored.duration == 130)
        #expect(restored.accent == .pink)
        #expect(restored.glassDimming == 0.3)
        #expect(restored.startHidden)
        #expect(!EditorPreferences(defaults: defaults).options.closeAfterSaving)
    }
}
