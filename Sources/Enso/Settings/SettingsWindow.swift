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
    private let environment: AppEnvironment
    private var onClose: ((NSWindow) -> Void)?

    init(environment: AppEnvironment = .live, login: LoginItem = LoginItem()) {
        self.environment = environment
        let actions = SettingsActions(
            preferences: environment.preferences, editor: environment.editorPreferences,
            shortcuts: environment.shortcuts, disableLogin: {
                login.setEnabled(false)
                return login.errorMessage
            }, resetUpdates: environment.updater.reset)
        let window = SettingsStyledWindow(
            contentRect: NSRect(origin: .zero, size: WindowMetrics.settingsSize),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.preferences = environment.preferences
        let view = SettingsView(login: login, actions: actions, library: environment.library, updater: environment.updater)
        window.host(view.environmentObject(environment.preferences), title: "Enso Settings")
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

    func present(onClose: ((NSWindow) -> Void)? = nil) {
        self.onClose = onClose
        window.prepareForPresentation()
        if !window.isOnActiveSpace { window.orderOut(nil) }
        if window.screen == nil { window.center() }

        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if !NSApp.isActive { window.orderFrontRegardless() }
    }

    func windowDidResignKey(_ notification: Notification) {
        environment.shortcuts.stopRecording()
    }

    func windowWillClose(_ notification: Notification) {
        environment.editorPreferences.flush()
        environment.shortcuts.stopRecording()
        let completion = onClose
        onClose = nil
        completion?(window)
    }
}
