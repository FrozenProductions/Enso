import AppKit
import Testing

@testable import Enso

/// Changes application activation policy and puts real windows on the current desktop.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_TEST_WINDOWS"] == "1"),
      arguments: [false, true])
@MainActor func editorReturnsToOriginalWheelPage(animated: Bool) async throws {
    let app = NSApplication.shared
    let originalPolicy = app.activationPolicy()
    defer { app.setActivationPolicy(originalPolicy) }
    try await withTemporaryDefaults { defaults in
        try await withTemporaryStore { store in
            for index in 0...7 { _ = try store.create("return 1", named: "Item \(index)") }
            let environment = AppEnvironment(defaults: defaults, store: store, executor: Executor { _, _ in })
            environment.preferences.disableAnimations = !animated
            try await environment.library.refresh()
            let windows = WindowCoordinator(environment: environment) { _ in }
            let wheel = windows.panel
            let editor = windows.editor
            defer {
                editor.window.close()
                wheel.orderOut(nil)
            }
            windows.showWheel()
            wheel.showScripts(page: 1)
            await editor.present(environment.library.files[7])
            try await waitUntil { !wheel.isMorphing }
            #expect(editor.window.isVisible)
            #expect(editor.window.firstResponder === editor.workspace.editor)
            #expect(EnsoWindow.hasOpenWindows)
            windows.showWheel()
            wheel.dismiss()
            editor.window.performClose(nil)
            try await waitUntil { !wheel.isMorphing && wheel.isOpen }
            #expect(!editor.window.isVisible)
            #expect(!EnsoWindow.hasOpenWindows)
            #expect(wheel.scriptReturn.page == 1)
            #expect(wheel.alphaValue == 1)
        }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_TEST_WINDOWS"] == "1"))
@MainActor func settingsReturnsOnlyForWheelPresentation() async throws {
    let app = NSApplication.shared
    let originalPolicy = app.activationPolicy()
    defer { app.setActivationPolicy(originalPolicy) }
    try await withTemporaryDefaults { defaults in
        let environment = AppEnvironment(defaults: defaults, executor: Executor { _, _ in })
        environment.preferences.disableAnimations = true
        environment.preferences.wheelStartScreen = .scriptList
        let windows = WindowCoordinator(environment: environment) { _ in }
        let wheel = windows.panel
        defer { wheel.orderOut(nil) }
        for (fromWheel, enabled) in [(false, true), (true, false), (true, true)] {
            environment.preferences.returnAfterSettings = enabled
            if fromWheel { wheel.present(startingAt: .home) { _ in } }
            windows.showSettings(fromWheel: fromWheel)
            let settings = try #require(app.windows.first { $0 is SettingsStyledWindow && $0.isVisible })
            #expect(!wheel.isOpen)
            settings.close()
            try await waitUntil { !wheel.presentation.state.awaitingReturn }
            #expect(wheel.isOpen == (fromWheel && enabled))
            #expect(wheel.scriptReturn.page == nil)
        }
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_TEST_WINDOWS"] == "1"))
@MainActor func menuEditorCancellationKeepsFocusAndDoesNotReturnWheel() async throws {
    let app = NSApplication.shared
    let originalPolicy = app.activationPolicy()
    defer { app.setActivationPolicy(originalPolicy) }
    try await withTemporaryDefaults { defaults in
        try await withTemporaryStore { store in
            var prompts = UserPrompts()
            var decisions: [UserPrompts.Changes] = [.cancel, .discard]
            prompts.changes = { _, _ in decisions.removeFirst() }
            let environment = AppEnvironment(defaults: defaults, store: store, prompts: prompts)
            let windows = WindowCoordinator(environment: environment) { _ in }
            let editor = windows.editor
            let window = editor.window
            defer { window.close() }
            await windows.openFromMenu(chooseFile: false)
            editor.workspace.editor.insertText("changed", replacementRange: NSRange(0..<0))
            window.performClose(nil)
            try await waitUntil { decisions.count == 1 && !editor.workspace.isBusy }
            #expect(window.isVisible)
            #expect(editor.workspace.editor.string == "changed")
            #expect(window.firstResponder === editor.workspace.editor)
            window.performClose(nil)
            try await waitUntil { !window.isVisible }
            #expect(!windows.panel.isVisible)
        }
    }
}
