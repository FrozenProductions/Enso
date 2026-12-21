import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

#if DEBUG
@Test @MainActor func debugTourLeavesReleaseOnboardingPending() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let welcome = WelcomeWindow(defaults: defaults) { _ in }
        welcome.finish()
        #expect(!WelcomeWindow.needsWelcome(in: defaults))
        #expect(!defaults.bool(forKey: "hasCompletedWelcome"))
    }
}
#endif

@Test @MainActor func closingWelcomeDismissesItWithoutOpeningTheWheel() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        #expect(WelcomeWindow.needsWelcome(in: defaults))
        var exit: WelcomeWindow.Exit?
        let welcome = WelcomeWindow(defaults: defaults) { exit = $0 }
        welcome.window.close()
        #expect(exit == .close)
        #expect(!WelcomeWindow.needsWelcome(in: defaults))
    }
}

@Test @MainActor func upgradingShowsWelcomeOnceAndPreservesPreferences() throws {
    _ = NSApplication.shared
    try withTemporaryDefaults { defaults in
        let shortcut = try JSONEncoder().encode(Shortcut.standard)
        defaults.set(shortcut, forKey: ShortcutStore.storageKey)
        defaults.set(true, forKey: "startHidden")
        #expect(WelcomeWindow.needsWelcome(in: defaults))

        var exit: WelcomeWindow.Exit?
        let welcome = WelcomeWindow(defaults: defaults) { exit = $0 }
        welcome.finish()
        #expect(exit == .wheel)
        #expect(!WelcomeWindow.needsWelcome(in: defaults))
        #expect(defaults.data(forKey: ShortcutStore.storageKey) == shortcut)
        #expect(defaults.bool(forKey: "startHidden"))
    }
}

@Test @MainActor func welcomeWheelLetsUsersExploreBeforeChoosingScripts() {
    let tour = WelcomeTour()
    tour.toggle()
    for option in [WheelOption.quit, .roblox, .settings] {
        tour.select(option)
        #expect(tour.hint != nil)
        #expect(tour.step == .home)
    }
    tour.select(.scripts)
    tour.select(.viewScripts)
    #expect(tour.step == .scripts)
    #expect(tour.hint != nil)
    tour.back()
    #expect(tour.step == .home)
    #expect(tour.hint == nil)
}

@Test @MainActor func welcomeSavesAnEditedScriptAndOpensTheWheel() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        try await withTemporaryDefaults { defaults in
            var exit: WelcomeWindow.Exit?
            let welcome = WelcomeWindow(defaults: defaults, store: store) { exit = $0 }
            let tour = welcome.tour
            welcome.window.layoutIfNeeded()
            tour.handleShortcut()
            try await waitUntil { tour.step == .home }
            #expect(tour.handleWheelKey(UInt16(kVK_Tab), flags: []))
            #expect(tour.handleWheelKey(UInt16(kVK_Return), flags: []))
            try #require(tour.step == .scripts)
            tour.select(.createScript)
            let editor = tour.workspace.editor
            try await waitUntil {
                welcome.window.layoutIfNeeded()
                return welcome.window.firstResponder === editor
            }
            #expect(try store.list().isEmpty)
            editor.insertText("My greeting", replacementRange: editor.selectedRange())
            let draft = editor.string
            #expect(draft.contains("My greeting"))
            welcome.window.saveScript(nil)
            tour.workspace.proposedName = "First"
            await tour.workspace.commitName(save: true)
            let file = try #require(store.list().first)
            #expect(try store.read(file.url) == draft)
            if EditorPreferences.shared.options.closeAfterSaving {
                try await waitUntil { tour.step == .saved }
            }
            #expect(exit == nil)
            welcome.finish()
            #expect(exit == .wheel)
        }
    }
}

@Test @MainActor func legacyPreferencesKeepSettingsButLeaveOnboardingPending() throws {
    try withTemporaryDefaults { defaults in
        let legacy = "EnsoTests." + UUID().uuidString
        defer { defaults.removePersistentDomain(forName: legacy) }
        let shortcut = try JSONEncoder().encode(Shortcut.standard)
        defaults.setPersistentDomain([
            "hasCompletedWelcome": true, "hasCompletedDebugWelcome": true,
            "startHidden": true, "wheelSize": 280, ShortcutStore.storageKey: shortcut,
            "scriptOrder.test": ["Second.luau", "First.luau"]
        ], forName: legacy)
        defaults.set(400, forKey: "wheelSize")
        LegacyPreferences.migrate(in: defaults, from: legacy)
        #expect(WelcomeWindow.needsWelcome(in: defaults))
        #expect(defaults.object(forKey: "hasCompletedWelcome") == nil)
        #expect(defaults.data(forKey: ShortcutStore.storageKey) == shortcut)
        #expect(defaults.bool(forKey: "startHidden"))
        #expect(defaults.integer(forKey: "wheelSize") == 400)
        #expect(defaults.stringArray(forKey: "scriptOrder.test") == ["Second.luau", "First.luau"])
        defaults.removeObject(forKey: "startHidden")
        LegacyPreferences.migrate(in: defaults, from: legacy)
        #expect(!defaults.bool(forKey: "startHidden"))
    }
}
