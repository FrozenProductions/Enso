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
    private var handler: EventHandlerRef?
    private var onShortcut: ((Bool) -> Void)?
    private var reference: EventHotKeyRef?
    private var monitor: Any?
    static let storageKey = "orbitShortcut"

    func installHandler(_ onShortcut: @escaping (Bool) -> Void) -> OSStatus {
        self.onShortcut = onShortcut
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        return InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                let pressed = GetEventKind(event) == kEventHotKeyPressed
                DispatchQueue.main.async {
                    ShortcutStore.shared.onShortcut?(pressed)
                }
                return noErr
            }, events.count, &events, nil, &handler)
    }

    func start() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey) {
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
        if reference != nil, current.code == shortcut.code, current.modifiers == shortcut.modifiers {
            message = nil
            return
        }
        // Register the replacement first so an unavailable shortcut leaves the working one active.
        var candidate: EventHotKeyRef?
        let id = EventHotKeyID(signature: 0x4F52_4254, id: 1)
        guard
            RegisterEventHotKey(
                shortcut.code, shortcut.modifiers, id,
                GetApplicationEventTarget(), 0, &candidate) == noErr
        else {
            message = "Shortcut unavailable. Try another."
            return
        }
        if let reference { UnregisterEventHotKey(reference) }
        reference = candidate
        current = shortcut
        message = nil
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(shortcut), forKey: Self.storageKey)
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
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == kVK_Escape {
                self?.stopRecording()
            } else if let shortcut = Shortcut.capture(event) {
                self?.apply(shortcut)
            } else {
                self?.message = "Use ⌘, ⌥ or ⌃ with a key."
            }
            return nil
        }
    }

    func stopRecording() {
        if recording { message = nil }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    func shutdown() {
        stopRecording()
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        onShortcut = nil
    }
}
