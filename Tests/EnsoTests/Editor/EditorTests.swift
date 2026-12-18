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
        editor.present(ScriptFile(url: file, modified: .now))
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

@Test @MainActor func scriptEditsTrackSavedUTF8Bytes() throws {
    _ = NSApplication.shared
    try withTemporaryDirectory { directory in
        let store = ScriptStore(directory: directory)
        let original = "caf\u{E9}"
        let edited = "cafe\u{301}"
        let url = try store.create(original, named: "Unicode")
        let workspace = ScriptWorkspace(store: store)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        workspace.window = window
        defer { window.close() }

        try #require(workspace.open(ScriptFile(url: url, modified: .now)))
        #expect(!workspace.canSave && !window.isDocumentEdited)
        workspace.editor.insertText(edited, replacementRange: NSRange(location: 0, length: (original as NSString).length))
        #expect(workspace.canSave && window.isDocumentEdited)
        workspace.save()
        #expect(!workspace.canSave && !window.isDocumentEdited)
        #expect(try Data(contentsOf: url) == Data(edited.utf8))
    }
}

@MainActor
private func makeDirtyWorkspace(store: ScriptStore) throws -> (
    workspace: ScriptWorkspace, item: ScriptFile, url: URL, other: ScriptFile, otherURL: URL
) {
    let url = try store.create("disk", named: "Moon")
    let otherURL = try store.create("second", named: "Other")
    let files = try store.list()
    let item = try #require(files.first { $0.name == "Moon" })
    let other = try #require(files.first { $0.name == "Other" })
    let workspace = ScriptWorkspace(store: store)
    try #require(workspace.openDocument(item) { true })
    workspace.editor.insertText("draft", replacementRange: NSRange(location: 0, length: 4))
    workspace.editor.setSelectedRange(NSRange(location: 1, length: 2))
    return (workspace, item, url, other, otherURL)
}

@Test @MainActor func dirtyDraftBlocksTrashOnlyForOpenScript() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, item, url, _, otherURL) = try makeDirtyWorkspace(store: store)
        #expect(workspace.blocksTrash(of: url))
        #expect(!workspace.blocksTrash(of: otherURL))
        #expect(try workspace.openDocument(item) { Issue.record("Prompted on same script"); return false })
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func decliningOpenPreservesDraftAndSelection() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, other, _) = try makeDirtyWorkspace(store: store)
        #expect(try workspace.openDocument(other) { false } == false)
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func unreadableOpenFailsBeforePromptingAndKeepsDraft() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try makeDirtyWorkspace(store: store)
        try Data([0xff]).write(to: otherURL)
        #expect(throws: (any Error).self) {
            try workspace.openDocument(other) {
                Issue.record("Prompted before checking readability")
                return true
            }
        }
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func destinationDisappearingDuringConfirmationFailsAndKeepsDraft() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try makeDirtyWorkspace(store: store)
        #expect(throws: (any Error).self) {
            try workspace.openDocument(other) {
                // Simulate the other file disappearing while a user considers Don't Save.
                try? FileManager.default.moveItem(at: otherURL, to: otherURL.appendingPathExtension("moved"))
                return true
            }
        }
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func openingReadableScriptReplacesDraftAndClearsTrashBlock() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try makeDirtyWorkspace(store: store)
        #expect(try workspace.openDocument(other) { true })
        #expect(workspace.editor.string == "second")
        #expect(!workspace.blocksTrash(of: otherURL))
    }
}

@Test @MainActor func libraryRenamePreservesDraftAndSelection() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, _, _) = try makeDirtyWorkspace(store: store)
        workspace.beginNaming(.rename)
        #expect(workspace.proposedName == "Moon")
        workspace.proposedName = "Other"
        workspace.commitName(save: false)
        #expect(workspace.name == "Moon")
        #expect(workspace.nameError == ScriptStore.Failure.duplicate.errorDescription)
        #expect(workspace.naming == .rename)
        workspace.proposedName = "Night"
        workspace.commitName(save: false)
        let new = try #require(store.list().first { $0.name == "Night" }).url
        #expect(workspace.name == "Night")
        #expect(workspace.naming == nil && workspace.nameError == nil)
        #expect(workspace.blocksTrash(of: new))
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
        #expect(try store.read(new) == "disk")
    }
}

@Test @MainActor func saveAfterRenameDetectsExternalChanges() throws {
    _ = NSApplication.shared
    try withTemporaryStore { store in
        let (workspace, _, _, _, _) = try makeDirtyWorkspace(store: store)
        workspace.beginNaming(.rename)
        workspace.proposedName = "Night"
        workspace.commitName(save: false)
        let new = try #require(store.list().first { $0.name == "Night" }).url
        // Saving a renamed dirty document still compares against the original disk bytes.
        try "external".write(to: new, atomically: true, encoding: .utf8)
        #expect(throws: ScriptStore.Failure.changed) { try workspace.saveEdits() }
        #expect(workspace.blocksTrash(of: new))
        #expect(try store.read(new) == "external")
    }
}

@Test @MainActor func workspaceOpenPreservesExternalLocationAndSaveCopyUsesLibrary() throws {
    _ = NSApplication.shared
    try withTemporaryDirectory { directory in
        let library = ScriptStore(directory: directory.appending(component: "library"))
        let external = ScriptStore(directory: directory.appending(component: "external"))
        let url = try external.create("one", named: "Example")
        let workspace = ScriptWorkspace(store: library)
        let file = try #require(external.list().first)
        try #require(workspace.openDocument(file, from: external) { true })
        workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
        #expect(try !workspace.openDocument(nil) { false })
        try workspace.saveEdits()
        #expect(try external.read(url) == "two")
        try workspace.saveEdits(as: "Copy")
        #expect(try external.list().count == 2)
        try #require(workspace.openDocument(nil) { true })
        try workspace.saveEdits(as: "New")
        #expect(try library.list().map(\.name) == ["New"])
    }
}
