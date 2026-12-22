import AppKit
import Carbon.HIToolbox

/// Each successful registration or monitor returns its own cleanup action.
@MainActor
protocol ShortcutRegistrar: AnyObject {
    func installHandler(_ receive: @escaping (Bool) -> Void) -> OSStatus
    func removeHandler()
    func register(_ shortcut: Shortcut) -> (() -> Void)?
    func monitorKeyDown(_ receive: @escaping (NSEvent) -> Void) -> (() -> Void)?
}

@MainActor
final class CarbonShortcutRegistrar: ShortcutRegistrar {
    private static var nextID: UInt32 = 1
    let id: EventHotKeyID
    private var handler: EventHandlerRef?
    private var receive: ((Bool) -> Void)?

    init() {
        id = EventHotKeyID(signature: 0x4F52_4254, id: Self.nextID)
        Self.nextID += 1
    }

    func installHandler(_ receive: @escaping (Bool) -> Void) -> OSStatus {
        self.receive = receive
        guard handler == nil else { return noErr }
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        // Carbon keeps a raw context pointer until the handler is removed.
        let context = Unmanaged.passRetained(self)
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<CarbonShortcutRegistrar>.fromOpaque(context).takeUnretainedValue()
                var key = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
                guard result == noErr, key.signature == owner.id.signature, key.id == owner.id.id else {
                    return OSStatus(eventNotHandledErr)
                }
                let pressed = GetEventKind(event) == kEventHotKeyPressed
                DispatchQueue.main.async { [weak owner] in owner?.receive?(pressed) }
                return noErr
            }, events.count, &events, context.toOpaque(), &handler)
        if status != noErr {
            self.receive = nil
            context.release()
        }
        return status
    }

    func removeHandler() {
        receive = nil
        guard let handler else { return }
        let status = RemoveEventHandler(handler)
        guard status == noErr else {
            NSLog("Couldn’t remove shortcut handler (%d)", status)
            return
        }
        self.handler = nil
        Unmanaged.passUnretained(self).release()
    }

    func register(_ shortcut: Shortcut) -> (() -> Void)? {
        var reference: EventHotKeyRef?
        guard RegisterEventHotKey(
            shortcut.code, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &reference
        ) == noErr, let reference else { return nil }
        return { UnregisterEventHotKey(reference) }
    }

    func monitorKeyDown(_ receive: @escaping (NSEvent) -> Void) -> (() -> Void)? {
        guard let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            receive(event)
            return nil
        }) else { return nil }
        return { NSEvent.removeMonitor(monitor) }
    }
}
