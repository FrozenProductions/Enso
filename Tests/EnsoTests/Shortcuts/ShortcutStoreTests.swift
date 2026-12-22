import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

@MainActor
final class TestRegistrar: ShortcutRegistrar {
    enum Action: Equatable {
        case install, removeHandler, register(Shortcut), unregister(Shortcut), monitor, removeMonitor
    }

    var actions: [Action] = []
    var conflict = false
    var installStatus: OSStatus = noErr
    var handler: ((Bool) -> Void)?
    var monitor: ((NSEvent) -> Void)?

    func installHandler(_ receive: @escaping (Bool) -> Void) -> OSStatus {
        actions.append(.install)
        if installStatus == noErr { handler = receive }
        return installStatus
    }

    func removeHandler() {
        actions.append(.removeHandler)
        handler = nil
    }

    func register(_ shortcut: Shortcut) -> (() -> Void)? {
        actions.append(.register(shortcut))
        guard !conflict else { return nil }
        return { self.actions.append(.unregister(shortcut)) }
    }

    func monitorKeyDown(_ receive: @escaping (NSEvent) -> Void) -> (() -> Void)? {
        actions.append(.monitor)
        monitor = receive
        return {
            self.actions.append(.removeMonitor)
            self.monitor = nil
        }
    }
}

@Test(arguments: [false, true]) @MainActor func shortcutDefaultsWhenMissingOrCorrupt(corrupt: Bool) throws {
    try withTemporaryDefaults { defaults in
        if corrupt { defaults.set(Data("broken".utf8), forKey: "orbitShortcut") }
        let registrar = TestRegistrar()
        let store = ShortcutStore(defaults: defaults, registrar: registrar)
        defer { store.shutdown() }
        store.start { _ in }
        #expect(registrar.actions == [.install, .register(.standard)])
        #expect(store.current == .standard)
        let data = try #require(defaults.data(forKey: "orbitShortcut"))
        #expect(try JSONDecoder().decode(Shortcut.self, from: data) == .standard)
    }
}

@Test @MainActor func shortcutReplacementPreservesWorkingBindingUntilSuccess() throws {
    try withTemporaryDefaults { defaults in
        let saved = Data(#"{"code":0,"modifiers":256,"label":"⌘ A"}"#.utf8)
        defaults.set(saved, forKey: "orbitShortcut")
        let old = Shortcut(code: 0, modifiers: 256, label: "⌘ A")
        let registrar = TestRegistrar()
        let store = ShortcutStore(defaults: defaults, registrar: registrar)
        store.start { _ in }
        let original = defaults.data(forKey: "orbitShortcut")
        store.apply(old)
        registrar.conflict = true
        store.apply(.standard)
        #expect(store.current == old)
        #expect(store.message != nil)
        #expect(defaults.data(forKey: "orbitShortcut") == original)
        #expect(registrar.actions == [.install, .register(old), .register(.standard)])

        registrar.conflict = false
        store.apply(.standard)
        #expect(store.current == .standard)
        #expect(store.message == nil)
        #expect(registrar.actions.suffix(2) == [.register(.standard), .unregister(old)])
        let data = try #require(defaults.data(forKey: "orbitShortcut"))
        #expect(try JSONDecoder().decode(Shortcut.self, from: data) == .standard)
        store.shutdown()
        #expect(registrar.actions.suffix(2) == [.unregister(.standard), .removeHandler])
    }
}

@Test @MainActor func shortcutCallbacksAndRecordingEndAtShutdown() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let registrar = TestRegistrar()
        let store = ShortcutStore(defaults: defaults, registrar: registrar)
        var presses: [Bool] = []
        store.start { presses.append($0) }
        let handle = try #require(registrar.handler)
        handle(true)
        handle(false)
        store.record()
        #expect(store.recording)
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false, keyCode: UInt16(kVK_Escape)))
        registrar.monitor?(escape)
        store.stopRecording()
        #expect(!store.recording)
        #expect(registrar.monitor == nil)
        store.record()
        store.shutdown()
        store.shutdown()
        handle(true)
        #expect(presses == [true, false])
        #expect(!store.recording)
        #expect(registrar.actions == [
            .install, .register(.standard), .monitor, .removeMonitor,
            .monitor, .removeMonitor, .unregister(.standard), .removeHandler,
        ])
    }
}

@Test(arguments: [false, true]) @MainActor func shortcutConflictDuringLaunch(needsWelcome: Bool) throws {
    try withTemporaryDefaults { defaults in
        let registrar = TestRegistrar()
        registrar.conflict = true
        let store = ShortcutStore(defaults: defaults, registrar: registrar)
        defer { store.shutdown() }
        let delegate = EnsoDelegate(environment: AppEnvironment(defaults: defaults, shortcuts: store))
        delegate.startShortcuts(needsWelcome: needsWelcome) { shortcut in
            #expect(shortcut == .standard)
            registrar.conflict = false
            return true
        }
        #expect((store.message != nil) == needsWelcome)
        #expect(registrar.actions == (needsWelcome
            ? [.install, .register(.standard)]
            : [.install, .register(.standard), .register(.standard)]))
    }
}

@Test @MainActor func shortcutRetryReinstallsFailedHandlerBeforeRegistering() throws {
    try withTemporaryDefaults { defaults in
        let registrar = TestRegistrar()
        registrar.installStatus = OSStatus(paramErr)
        let store = ShortcutStore(defaults: defaults, registrar: registrar)
        defer { store.shutdown() }
        let delegate = EnsoDelegate(environment: AppEnvironment(defaults: defaults, shortcuts: store))
        delegate.startShortcuts(needsWelcome: true) { _ in
            registrar.installStatus = noErr
            return true
        }
        #expect(store.message == nil)
        #expect(registrar.actions == [.install, .install, .register(.standard)])
    }
}
