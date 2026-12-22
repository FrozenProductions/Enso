import Carbon.HIToolbox
import SwiftUI

@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    // Debug and installed builds share the same bundle identifier and defaults.
    #if DEBUG
    private static let completionKey = "hasCompletedDebugWelcome"
    #else
    private static let completionKey = "hasCompletedWelcome"
    #endif

    let window: ScriptWindow
    let tour: WelcomeTour
    private let shortcuts: ShortcutStore
    private let defaults: UserDefaults
    enum Exit { case close, wheel }
    private let onClose: (Exit) -> Void
    private var exit = Exit.close
    private var keyMonitor: Any?

    static func needsWelcome(in defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: completionKey)
    }

    init(environment: AppEnvironment, onClose: @escaping (Exit) -> Void) {
        defaults = environment.defaults
        shortcuts = environment.shortcuts
        self.onClose = onClose
        tour = WelcomeTour(environment: environment)
        window = ScriptWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 564),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.hostsWelcome = true
        window.preferences = environment.preferences
        tour.workspace.window = window
        tour.workspace.onCloseAfterSaving = { [weak tour] in tour?.completeSave() }
        window.host(WelcomeView(tour: tour) { [weak self] in
            self?.finish()
        }.environmentObject(shortcuts).environmentObject(environment.preferences), title: "Welcome to Enso")
        // Give WindowServer a hit target even where the glass is completely clear.
        window.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.01)
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    func finish() {
        tour.workspace.afterConfirmation { [self] in
            exit = .wheel
            window.close()
        }
    }

    func present() {
        window.prepareForPresentation()
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
        window.orderFrontRegardless()
        NSApp.activate()
        // The switch from accessory to regular can finish on the next run loop.
        DispatchQueue.main.async { [weak window] in
            guard let window, window.isVisible, !window.isKeyWindow else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard keyMonitor == nil else { return }
        tour.modifiers = NSEvent.modifierFlags
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { [weak self] event in
            guard let self, window.isKeyWindow else { return event }
            if event.type == .keyDown, !NSApp.isFullKeyboardAccessEnabled,
               tour.handleWheelKey(event.keyCode, flags: event.modifierFlags) { return nil }
            guard tour.step == .shortcut else { return event }
            guard !shortcuts.recording else { return event }
            tour.updateKeys(event, shortcut: shortcuts.current)
            return event
        }
    }

    private func stopTrackingKeys() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        tour.resetKeys()
    }

    func windowDidResignKey(_ notification: Notification) {
        stopTrackingKeys()
        shortcuts.stopRecording()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if tour.workspace.canCloseImmediately { return true }
        tour.workspace.afterConfirmation { sender.close() }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        stopTrackingKeys()
        shortcuts.stopRecording()
        tour.workspace.didClose()
        defaults.set(true, forKey: Self.completionKey)
        onClose(exit)
    }
}

/// Guides the user through a simulated wheel with a real editor. Saving the
/// sample writes to the supplied script store.
@MainActor
@Observable
final class WelcomeTour {
    enum Step: Int { case shortcut, home, scripts, editor, saved }

    let workspace: ScriptWorkspace

    init(environment: AppEnvironment) {
        workspace = ScriptWorkspace(environment: environment)
    }

    private(set) var step = Step.shortcut
    private(set) var navigation = WheelNavigation()
    private(set) var hint: String?

    var modifiers: NSEvent.ModifierFlags = []
    private(set) var keyDown = false
    private(set) var shortcutTriggered = false

    func updateKeys(_ event: NSEvent, shortcut: Shortcut) {
        if event.type == .flagsChanged {
            // Only light newly pressed modifiers. Releasing a recorded chord can
            // leave other modifiers held after the recorder has already closed.
            modifiers.formIntersection(event.modifierFlags)
            if let flag = Self.modifier(for: event.keyCode), event.modifierFlags.contains(flag) {
                modifiers.insert(flag)
            }
        } else if UInt32(event.keyCode) == shortcut.code {
            keyDown = event.type == .keyDown
        }
    }

    private static func modifier(for code: UInt16) -> NSEvent.ModifierFlags? {
        switch Int(code) {
        case kVK_Command, kVK_RightCommand: .command
        case kVK_Shift, kVK_RightShift: .shift
        case kVK_Option, kVK_RightOption: .option
        case kVK_Control, kVK_RightControl: .control
        default: nil
        }
    }

    func resetKeys() {
        modifiers = []
        keyDown = false
        shortcutTriggered = false
    }

    var hasSavedScript: Bool { step == .saved || (step == .editor && !workspace.canSave) }

    func handleWheelKey(_ code: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        guard step == .home || step == .scripts else { return false }
        switch WheelKeyCommand.classify(code, flags: flags) {
        case .step(let backward):
            hint = nil
            navigation.stepFocus(backward: backward)
        case .activate:
            guard let option = navigation.visibleFocus else { return false }
            select(option)
        default: return false
        }
        return true
    }

    func completeSave() {
        guard step == .editor else { return }
        closeEditor()
        step = .saved
    }

    private func closeEditor() {
        workspace.didClose()
        (workspace.window as? ScriptWindow)?.workspace = nil
        workspace.window?.title = "Welcome to Enso"
    }

    func handleShortcut() {
        // Carbon consumes the final key press before local keyDown delivery.
        if step == .shortcut {
            shortcutTriggered = true
        } else {
            toggle()
        }
    }

    func toggle() {
        resetKeys()
        if step == .editor {
            back()
            return
        }
        hint = nil
        navigation = WheelNavigation()
        step = step == .shortcut ? .home : .shortcut
    }

    func back() {
        hint = nil
        switch step {
        case .shortcut: break
        case .home: toggle()
        case .scripts: select(.back)
        case .saved: step = .scripts
        case .editor:
            workspace.afterConfirmation { [self] in
                closeEditor()
                step = .scripts
            }
        }
    }

    func select(_ option: WheelOption) {
        guard step == .home || step == .scripts, navigation.controls.contains(option) else { return }
        hint = nil
        navigation.select(option) { action in
            switch action {
            case .createScript:
                let greeting = "Hello, Enso!"
                let draft = "local message = \"\(greeting)\"\nprint(message)"
                Task {
                    guard step == .scripts, await workspace.open(draft: draft), step == .scripts else { return }
                    workspace.editor.setSelectedRange((draft as NSString).range(of: greeting))
                    (workspace.window as? ScriptWindow)?.workspace = workspace
                    step = .editor
                }
            case .viewScripts: hint = "View Scripts is where your saved files will appear. Choose Create Script to make one."
            case .settings: hint = "Settings lets you customize the wheel and shortcut. Try Scripts at the top."
            case .roblox: hint = "This opens Roblox outside the tour. Choose Scripts to start writing."
            case .quit: hint = "Quit stops Enso and its shortcut. Choose Scripts at the top to continue."
            default: break
            }
        }
        if option == .scripts { step = .scripts }
        if option == .back { step = .home }
    }
}
