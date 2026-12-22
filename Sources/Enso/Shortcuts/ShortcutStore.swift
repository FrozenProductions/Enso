import Carbon.HIToolbox
import SwiftUI

/// Owns the global Carbon hot key and the temporary local key monitor used
/// while recording a replacement.
@MainActor
final class ShortcutStore: ObservableObject {
    static let shared = ShortcutStore()
    @Published private(set) var current: Shortcut = .standard
    @Published private(set) var recording = false
    @Published private(set) var message: String?
    static let storageKey = "orbitShortcut"
    private let defaults: UserDefaults
    private let registrar: any ShortcutRegistrar
    private(set) var hasHandler = false
    private var onShortcut: ((Bool) -> Void)?
    private var unregister: (() -> Void)?
    private var removeMonitor: (() -> Void)?

    init(defaults: UserDefaults = .standard, registrar: any ShortcutRegistrar = CarbonShortcutRegistrar()) {
        self.defaults = defaults
        self.registrar = registrar
    }

    isolated deinit {
        removeMonitor?()
        unregister?()
        if hasHandler { registrar.removeHandler() }
    }

    func start(_ onShortcut: @escaping (Bool) -> Void) {
        self.onShortcut = onShortcut
        guard unregister == nil else { return }
        current = .standard
        if let data = defaults.data(forKey: Self.storageKey) {
            do {
                current = try JSONDecoder().decode(Shortcut.self, from: data)
            } catch {
                NSLog("Invalid Enso shortcut: %@", error.localizedDescription)
            }
        }
        apply(current)
    }

    /// Stops recording and tries to switch shortcuts. A registration conflict
    /// leaves the previous binding active and sets `message` for the recorder.
    func apply(_ shortcut: Shortcut) {
        stopRecording()
        // Retry a failed handler installation before claiming a key we cannot receive.
        if !hasHandler {
            let status = registrar.installHandler { [weak self] pressed in self?.onShortcut?(pressed) }
            guard status == noErr else {
                message = "Couldn’t listen for shortcuts (\(status))."
                return
            }
            hasHandler = true
        }
        if unregister != nil, current.code == shortcut.code, current.modifiers == shortcut.modifiers {
            message = nil
            return
        }
        // Register the replacement first so an unavailable shortcut leaves the working one active.
        guard let candidate = registrar.register(shortcut) else {
            message = "Shortcut unavailable. Try another."
            return
        }
        unregister?()
        unregister = candidate
        current = shortcut
        message = nil
        do {
            defaults.set(try JSONEncoder().encode(shortcut), forKey: Self.storageKey)
        } catch {
            message = "Couldn’t save the shortcut. " + error.localizedDescription
        }
    }

    func record() {
        guard !recording else {
            stopRecording()
            return
        }
        message = nil
        removeMonitor = registrar.monitorKeyDown { [weak self] event in
            if event.keyCode == kVK_Escape {
                self?.stopRecording()
            } else if let shortcut = Shortcut.capture(event) {
                self?.apply(shortcut)
            } else {
                self?.message = "Use ⌘, ⌥ or ⌃ with a key."
            }
        }
        recording = removeMonitor != nil
        if !recording { message = "Couldn’t start recording the shortcut." }
    }

    func stopRecording() {
        if recording { message = nil }
        removeMonitor?()
        removeMonitor = nil
        recording = false
    }

    func shutdown() {
        stopRecording()
        unregister?()
        unregister = nil
        if hasHandler { registrar.removeHandler() }
        hasHandler = false
        onShortcut = nil
    }
}
