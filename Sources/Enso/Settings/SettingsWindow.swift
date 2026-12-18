import Luminare
import SwiftUI

@MainActor
final class SettingsStyledWindow: EnsoWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, isHeaderDragLocation(event.locationInWindow) {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }

    func isHeaderDragLocation(_ location: NSPoint) -> Bool {
        guard let contentView else { return false }
        let point = contentView.convert(location, from: nil)
        let bounds = contentView.bounds
        let distanceFromTop = contentView.isFlipped ? point.y - bounds.minY : bounds.maxY - point.y
        guard bounds.contains(point), distanceFromTop < EnvironmentValues().luminareTitleBarHeight else {
            return false
        }
        return ![NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].contains { kind in
            guard let button = standardWindowButton(kind), !button.isHidden else { return false }
            return button.bounds.contains(button.convert(location, from: nil))
        }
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
            contentRect: NSRect(x: 0, y: 0, width: 712, height: 620),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isRestorable = false
        window.title = "Enso Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        // AppKit’s automatic drag-region scan can assert with hosted Settings content.
        window.isMovableByWindowBackground = false
        // Keep Luminare’s native title-bar buttons above the SwiftUI hosting view.
        let container = NSViewController()
        container.view = NSView(frame: NSRect(origin: .zero, size: window.frame.size))
        let settings = NSHostingController(rootView: SettingsView(preferences: preferences))
        settings.sizingOptions = []
        settings.safeAreaRegions = []
        container.addChild(settings)
        settings.view.frame = container.view.bounds
        settings.view.autoresizingMask = [.width, .height]
        container.view.addSubview(settings.view)
        window.contentViewController = container
        window.titleBarButtonConfiguration = .default
        window.contentMinSize = NSSize(width: 660, height: 440)
        window.setContentSize(NSSize(width: 712, height: 620))
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.layoutIfNeeded()
        window.center()
        self.window = window
        super.init()
        window.delegate = self
    }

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
        defer { wheel = nil }
        guard preferences.returnAfterSettings, let wheel else { return }
        // Let AppKit finish closing Settings before the wheel takes focus.
        DispatchQueue.main.async { [weak wheel, weak window] in
            guard window?.isVisible != true else { return }
            wheel?.reopenHome()
        }
    }
}
