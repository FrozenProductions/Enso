import AppKit

@MainActor
final class SettingsStyledWindow: EnsoWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, isHeaderDragLocation(event.locationInWindow) {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    let window: EnsoWindow
    private weak var wheel: WheelPanel?
    private let preferences: Preferences

    init(preferences: Preferences = .shared) {
        self.preferences = preferences
        let window = SettingsStyledWindow(
            contentRect: NSRect(origin: .zero, size: WindowMetrics.settingsSize),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.host(SettingsView(preferences: preferences), title: "Enso Settings")
        window.contentMinSize = WindowMetrics.settingsMinimum
        window.setContentSize(WindowMetrics.settingsSize)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.layoutIfNeeded()
        window.center()
        self.window = window
        super.init()
        window.delegate = self
    }

    /// Remembers which wheel to restore on close if the user enabled that behavior.
    /// Menu presentations pass `nil` to clear any previous return destination.
    func present(from wheel: WheelPanel? = nil) {
        self.wheel = wheel
        window.prepareForPresentation()
        if !window.isOnActiveSpace { window.orderOut(nil) }
        if window.screen == nil { window.center() }

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if !NSApp.isActive { window.orderFrontRegardless() }
        wheel?.dismiss()
    }

    func windowWillClose(_ notification: Notification) {
        EditorPreferences.shared.flush()
        defer { wheel = nil }
        guard preferences.returnAfterSettings, let wheel else { return }
        wheel.returnAfterClosing(window)
    }
}
