import AppKit
import Testing

@testable import Enso

private final class SaveTestWindow: NSWindow {
    var closeCount = 0

    override func performClose(_ sender: Any?) {
        closeCount += 1
    }
}

@Test @MainActor func closeAfterSavingAppliesToBothSavePaths() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        let preferences = EditorPreferences(defaults: defaults)
        try await withTemporaryStore { store in
            let workspace = ScriptWorkspace(store: store, preferences: preferences)
            let window = SaveTestWindow(
                contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            workspace.window = window
            window.contentView = workspace.editor

            for enabled in [true, false] {
                preferences.options.closeAfterSaving = enabled
                window.closeCount = 0
                try #require(await workspace.open())
                workspace.editor.insertText("one", replacementRange: workspace.editor.selectedRange())
                await workspace.save()
                #expect(workspace.naming == .save)
                window.makeFirstResponder(nil)
                await workspace.commitName(save: true)
                // The UI save defers closing until the name popover has dismissed.
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
                #expect(window.closeCount == (enabled ? 1 : 0))
                #expect((workspace.savedNoticeDeadline != nil) == !enabled)
                if !enabled { #expect(window.firstResponder === workspace.editor) }
                let firstDeadline = workspace.savedNoticeDeadline
                #expect(!workspace.canSave)
                let url = store.directory.appending(component: workspace.name + ".luau")
                #expect(try store.read(url) == "one")
                workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
                window.makeFirstResponder(nil)
                await workspace.save()
                #expect(window.closeCount == (enabled ? 2 : 0))
                if !enabled {
                    #expect(window.firstResponder === workspace.editor)
                    #expect(workspace.savedNoticeDeadline != firstDeadline)
                }
                #expect(!workspace.canSave)
                #expect(try store.read(url) == "two")
            }
        }
    }
}
