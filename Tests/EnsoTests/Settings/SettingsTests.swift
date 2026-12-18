import AppKit
import Luminare
import SwiftUI
import Testing

@testable import Enso

@Test @MainActor func settingsHeaderDragLeavesWindowControlsAndBodyClickable() throws {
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
    for height in [620.0, 480.0, 580.0] {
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
        #expect(settings.window.contentViewController != nil)
        try checkTrafficLights(in: settings.window)
        settings.window.setContentSize(NSSize(width: 712, height: height))
        try checkTrafficLights(in: settings.window)
        settings.window.close()
        #expect(!settings.window.isVisible)
    }
}

@MainActor private func checkTrafficLights(in window: NSWindow) throws {
    window.layoutIfNeeded()
    let content = try #require(window.contentView)
    content.layoutSubtreeIfNeeded()
    let headerCenter = EnvironmentValues().luminareTitleBarHeight / 2
    let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
    let frames = try buttons.map { type in
        let button = try #require(window.standardWindowButton(type))
        #expect(button.superview === content)
        #expect(!button.isHidden)
        let frame = button.frame
        let distanceFromTop = content.isFlipped ? frame.midY : content.bounds.height - frame.midY
        #expect(abs(distanceFromTop - headerCenter) <= 1)
        return frame
    }.sorted { $0.minX < $1.minX }
    for (left, right) in zip(frames, frames.dropFirst()) {
        #expect(left.maxX < right.minX)
    }
}

@Test @MainActor func wheelPreviewKeepsControlsInPlace() {
    _ = NSApplication.shared
    let range = Preferences.sizes
    let sizes: [CGFloat] = [CGFloat(range.lowerBound), WheelGeometry.diameter, CGFloat(range.upperBound)]
    let heights = sizes.map { size in
        NSHostingView(rootView: WheelPreview(size: size)).fittingSize.height
    }
    #expect(heights[0] > 0)
    #expect(Set(heights).count == 1)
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
