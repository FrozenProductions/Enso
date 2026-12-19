import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

@Test @MainActor func welcomeSurvivesInterruptedFirstLaunch() throws {
    try withTemporaryDefaults { defaults in
        #expect(WelcomeWindow.needsWelcome(in: defaults))
        defaults.set(try JSONEncoder().encode(Shortcut.standard), forKey: ShortcutStore.storageKey)
        #expect(WelcomeWindow.needsWelcome(in: defaults))
        _ = NSApplication.shared
        var exit: WelcomeWindow.Exit?
        let welcome = WelcomeWindow(defaults: defaults) { exit = $0 }
        welcome.window.close()
        #expect(exit == .close)
        #expect(!WelcomeWindow.needsWelcome(in: defaults))
    }
}

@Test @MainActor func upgradeFromBeforeOnboardingShowsWelcomeOnce() throws {
    try withTemporaryDefaults { defaults in
        let shortcut = try JSONEncoder().encode(Shortcut.standard)
        defaults.set(shortcut, forKey: ShortcutStore.storageKey)
        defaults.set(true, forKey: "startHidden")
        #expect(WelcomeWindow.needsWelcome(in: defaults))
        _ = NSApplication.shared
        let welcome = WelcomeWindow(defaults: defaults) { _ in }
        welcome.window.close()
        #expect(!WelcomeWindow.needsWelcome(in: defaults))
        #expect(defaults.data(forKey: ShortcutStore.storageKey) == shortcut)
        #expect(defaults.bool(forKey: "startHidden"))
    }
}

@Test @MainActor func welcomePracticesScriptNavigation() {
    let tour = WelcomeTour()
    #expect(tour.step == .shortcut)
    tour.toggle()
    for option in [WheelOption.quit, .roblox, .settings] {
        tour.select(option)
        #expect(tour.hint != nil)
        #expect(tour.step == .home)
    }
    tour.select(.scripts)
    #expect(tour.hint == nil)
    #expect(tour.navigation.screen == .scripts)
    tour.select(.viewScripts)
    #expect(tour.step == .scripts)
    #expect(tour.hint != nil)
    tour.back()
    #expect(tour.navigation.screen == .main)
    tour.select(.scripts)
    tour.toggle()
    #expect(tour.step == .shortcut)
    tour.toggle()
    #expect(tour.navigation.screen == .main)
}

@Test @MainActor func welcomeEditsAndSavesInsideTour() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        try await withTemporaryDefaults { defaults in
            var exit: WelcomeWindow.Exit?
            let welcome = WelcomeWindow(defaults: defaults, store: store) { exit = $0 }
            let window = welcome.window
            let tour = welcome.tour
            window.layoutIfNeeded()
            tour.toggle()
            tour.select(.scripts)
            tour.select(.createScript)
            #expect(tour.step == .editor)
            let editor = tour.workspace.editor
            try await waitUntil {
                window.layoutIfNeeded()
                return window.firstResponder === editor
            }
            #expect(editor.window === window)
            #expect(window.workspace === tour.workspace)
            #expect(try store.list().isEmpty)
            #expect(!window.isDocumentEdited)
            #expect((editor.string as NSString).substring(with: editor.selectedRange()) == "Hello, Enso!")
            editor.insertText("My greeting", replacementRange: editor.selectedRange())
            window.saveScript(nil)
            #expect(tour.workspace.naming == .save)
            tour.workspace.proposedName = "First"
            tour.workspace.commitName(save: true)
            let file = try #require(store.list().first)
            #expect(try store.read(file.url) == "local message = \"My greeting\"\nprint(message)")
            if EditorPreferences.shared.options.closeAfterSaving {
                try await waitUntil { tour.step == .saved }
                #expect(window.workspace == nil)
            }
            #expect(tour.hasSavedScript)
            #expect(exit == nil)
            welcome.finish()
            #expect(exit == .wheel)
        }
    }
}

@Test @MainActor func welcomeKeysTrackModifiersAndLetterIndependently() throws {
    let tour = WelcomeTour()
    @MainActor func send(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags, code: UInt16) throws {
        let event = try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
            context: nil, characters: "e", charactersIgnoringModifiers: "e", isARepeat: false, keyCode: code))
        tour.updateKeys(event, shortcut: .standard)
    }
    let letter = UInt16(Shortcut.standard.code)
    try send(.flagsChanged, .command, code: 55)
    #expect(tour.modifiers.contains(.command))
    #expect(!tour.keyDown)
    try send(.keyDown, .command, code: letter)
    #expect(tour.keyDown)
    try send(.flagsChanged, [], code: 55)
    #expect(!tour.modifiers.contains(.command))
    #expect(tour.keyDown)
    try send(.keyUp, [], code: letter)
    #expect(!tour.keyDown)
    tour.handleShortcut()
    #expect(tour.shortcutTriggered)
    tour.resetKeys()
    #expect(!tour.shortcutTriggered)
}

@Test @MainActor func welcomeShortcutShowsKeyFeedbackBeforeOpeningWheel() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        let welcome = WelcomeWindow(defaults: defaults) { _ in }
        defer { welcome.window.close() }
        welcome.window.layoutIfNeeded()
        welcome.tour.handleShortcut()
        #expect(welcome.tour.step == .shortcut)
        #expect(welcome.tour.shortcutTriggered)
        try await waitUntil { welcome.tour.step == .home }
        #expect(!welcome.tour.shortcutTriggered)
    }
}

@Test @MainActor func welcomeWheelUsesTabAndReturn() {
    let tour = WelcomeTour()
    let tab = UInt16(kVK_Tab)
    #expect(!tour.handleWheelKey(tab, flags: []))
    tour.toggle()
    #expect(!tour.handleWheelKey(tab, flags: .command))
    #expect(tour.handleWheelKey(tab, flags: [.shift]))
    #expect(tour.navigation.visibleFocus == .settings)
    #expect(tour.handleWheelKey(tab, flags: []))
    #expect(tour.navigation.visibleFocus == .scripts)
    #expect(tour.handleWheelKey(UInt16(kVK_Return), flags: []))
    #expect(tour.step == .scripts)
    #expect(tour.navigation.visibleFocus == nil)
}

@Test @MainActor func finishingWelcomeWithoutSavingOpensWheel() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        var exit: WelcomeWindow.Exit?
        let welcome = WelcomeWindow(defaults: defaults) { exit = $0 }
        welcome.finish()
        #expect(exit == .wheel)
    }
}
