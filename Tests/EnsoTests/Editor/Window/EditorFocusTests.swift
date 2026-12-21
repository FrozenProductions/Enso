import AppKit
import Foundation
import Testing

@testable import Enso

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func editorTakesFocusAfterMorph() async throws {
    let app = NSApplication.shared
    let policy = app.activationPolicy()
    let configured = policy == .accessory || app.setActivationPolicy(.accessory)
    defer { app.setActivationPolicy(policy) }
    try await withTemporaryDirectory { directory in
        let panel = WheelPanel()
        let store = ScriptStore(directory: directory)
        let editor = EditorWindow(wheel: panel, store: store)
        let file = try store.create("return 1", named: "Focus")
        defer { panel.orderOut(nil) }
        panel.present { _ in }
        await editor.present(ScriptFile(url: file, modified: .now))
        let window = try #require(NSApp.windows.first { $0 is ScriptWindow && $0.title == file.lastPathComponent })
        defer { window.close() }
        try await waitUntil { !panel.isMorphing && NSApp.isActive && window.isKeyWindow }
        #expect(!panel.isMorphing)
        #expect(!panel.isVisible)
        #expect(window.firstResponder is LuauTextView)
        #expect(window.alphaValue == 1)
        // Keep the window delegate alive until deferred window.close().
        withExtendedLifetime(editor) {}
        try #require(configured, "This test needs a macOS session that allows accessory app activation.")
        #expect(NSApp.isActive)
        #expect(window.isKeyWindow)
    }
}
