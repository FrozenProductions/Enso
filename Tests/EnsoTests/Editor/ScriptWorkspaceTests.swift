import AppKit
import Foundation
import Testing

@testable import Enso

@Test @MainActor func scriptEditsTrackSavedUTF8Bytes() async throws {
    _ = NSApplication.shared
    try await withTemporaryDirectory { directory in
        let store = ScriptStore(directory: directory)
        let original = "caf\u{E9}"
        let edited = "cafe\u{301}"
        let url = try store.create(original, named: "Unicode")
        let workspace = ScriptWorkspace(store: store)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        workspace.window = window
        defer { window.close() }

        try #require(await workspace.open(ScriptFile(url: url, modified: .now)))
        #expect(!workspace.canSave && !window.isDocumentEdited)
        workspace.editor.insertText(edited, replacementRange: NSRange(location: 0, length: (original as NSString).length))
        #expect(workspace.canSave && window.isDocumentEdited)
        await workspace.save()
        #expect(!workspace.canSave && !window.isDocumentEdited)
        #expect(try Data(contentsOf: url) == Data(edited.utf8))
    }
}

@MainActor
private func makeDirtyWorkspace(store: ScriptStore) async throws -> (
    workspace: ScriptWorkspace, item: ScriptFile, url: URL, other: ScriptFile, otherURL: URL
) {
    let url = try store.create("disk", named: "Moon")
    let otherURL = try store.create("second", named: "Other")
    let files = try store.list()
    let item = try #require(files.first { $0.name == "Moon" })
    let other = try #require(files.first { $0.name == "Other" })
    let workspace = ScriptWorkspace(store: store)
    try #require(await workspace.openDocument(item) { true })
    workspace.editor.insertText("draft", replacementRange: NSRange(location: 0, length: 4))
    workspace.editor.setSelectedRange(NSRange(location: 1, length: 2))
    return (workspace, item, url, other, otherURL)
}

@Test @MainActor func dirtyDraftBlocksTrashOnlyForOpenScript() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, item, url, _, otherURL) = try await makeDirtyWorkspace(store: store)
        #expect(workspace.blocksTrash(of: url))
        #expect(!workspace.blocksTrash(of: otherURL))
        #expect(try await workspace.openDocument(item) { Issue.record("Prompted on same script"); return false })
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func decliningOpenPreservesDraftAndSelection() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, other, _) = try await makeDirtyWorkspace(store: store)
        #expect(try await workspace.openDocument(other) { false } == false)
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func unreadableOpenFailsBeforePromptingAndKeepsDraft() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try await makeDirtyWorkspace(store: store)
        try Data([0xff]).write(to: otherURL)
        await #expect(throws: (any Error).self) {
            try await workspace.openDocument(other) {
                Issue.record("Prompted before checking readability")
                return true
            }
        }
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func destinationDisappearingDuringConfirmationFailsAndKeepsDraft() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try await makeDirtyWorkspace(store: store)
        await #expect(throws: (any Error).self) {
            try await workspace.openDocument(other) {
                // Simulate the other file disappearing while a user considers Don't Save.
                try? FileManager.default.moveItem(at: otherURL, to: otherURL.appendingPathExtension("moved"))
                return true
            }
        }
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
    }
}

@Test @MainActor func openingReadableScriptReplacesDraftAndClearsTrashBlock() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, other, otherURL) = try await makeDirtyWorkspace(store: store)
        #expect(try await workspace.openDocument(other) { true })
        #expect(workspace.editor.string == "second")
        #expect(!workspace.blocksTrash(of: otherURL))
    }
}

@Test @MainActor func libraryRenamePreservesDraftAndSelection() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, _, _) = try await makeDirtyWorkspace(store: store)
        workspace.beginNaming(.rename)
        #expect(workspace.proposedName == "Moon")
        workspace.proposedName = "Other"
        await workspace.commitName(save: false)
        #expect(workspace.name == "Moon")
        #expect(workspace.nameError == ScriptStore.Failure.duplicate.errorDescription)
        #expect(workspace.naming == .rename)
        workspace.proposedName = "Night"
        await workspace.commitName(save: false)
        let new = try #require(store.list().first { $0.name == "Night" }).url
        #expect(workspace.name == "Night")
        #expect(workspace.naming == nil && workspace.nameError == nil)
        #expect(workspace.blocksTrash(of: new))
        #expect(workspace.editor.string == "draft")
        #expect(workspace.editor.selectedRange() == NSRange(location: 1, length: 2))
        #expect(try store.read(new) == "disk")
    }
}

@Test @MainActor func conflictingSaveLeavesOriginalFilenameAndDraftIntact() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, url, _, _) = try await makeDirtyWorkspace(store: store)
        workspace.beginNaming(.rename)
        workspace.proposedName = "Night"
        try "external".write(to: url, atomically: true, encoding: .utf8)
        await workspace.commitName(save: true)
        #expect(workspace.nameError == ScriptStore.Failure.changed.errorDescription)
        #expect(workspace.blocksTrash(of: url))
        #expect(workspace.editor.string == "draft")
        #expect(try store.read(url) == "external")
    }
}

@Test @MainActor func saveAfterRenameDetectsExternalChanges() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let (workspace, _, _, _, _) = try await makeDirtyWorkspace(store: store)
        workspace.beginNaming(.rename)
        workspace.proposedName = "Night"
        await workspace.commitName(save: false)
        let new = try #require(store.list().first { $0.name == "Night" }).url
        // Saving a renamed dirty document still compares against the original disk bytes.
        try "external".write(to: new, atomically: true, encoding: .utf8)
        await #expect(throws: ScriptStore.Failure.changed) { try await workspace.saveEdits() }
        #expect(workspace.blocksTrash(of: new))
        #expect(try store.read(new) == "external")
    }
}

@Test @MainActor func workspaceOpenPreservesExternalLocationAndSaveCopyUsesLibrary() async throws {
    _ = NSApplication.shared
    try await withTemporaryDirectory { directory in
        let library = ScriptStore(directory: directory.appending(component: "library"))
        let external = ScriptStore(directory: directory.appending(component: "external"))
        let url = try external.create("one", named: "Example")
        let workspace = ScriptWorkspace(store: library)
        let file = try #require(external.list().first)
        try #require(await workspace.openDocument(file, from: external) { true })
        workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
        #expect(try await workspace.openDocument(nil) { false } == false)
        try await workspace.saveEdits()
        #expect(try external.read(url) == "two")
        try await workspace.saveEdits(as: "Copy")
        #expect(try external.list().count == 2)
        try #require(await workspace.openDocument(nil) { true })
        try await workspace.saveEdits(as: "New")
        #expect(try library.list().map(\.name) == ["New"])
    }
}

@Test @MainActor func largeScriptTracksSameLengthEditsAtEnd() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let workspace = ScriptWorkspace(store: store)
        let script = String(repeating: "local x = 1\n", count: 8_533) + "return 1"
        try #require(await workspace.openDocument(nil, draft: script) { true })
        let last = NSRange(location: script.utf16.count - 1, length: 1)
        for index in 0..<200 {
            workspace.editor.insertText(index.isMultiple(of: 2) ? "2" : "3", replacementRange: last)
            #expect(!workspace.canCloseImmediately)
        }
        workspace.editor.insertText("1", replacementRange: last)
        #expect(workspace.canCloseImmediately)
    }
}

@Test @MainActor func restoringOneEditKeepsOtherUnicodeChangesDirty() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let workspace = ScriptWorkspace(store: store)
        // Reordering these combining marks preserves canonical equality and both encoded lengths.
        let original = "a\u{301}\u{323}"
        let reordered = "a\u{323}\u{301}"
        try #require(await workspace.openDocument(nil, draft: original + "1") { true })
        let first = NSRange(location: 0, length: original.utf16.count)
        let last = NSRange(location: NSMaxRange(first), length: 1)
        workspace.editor.insertText(reordered, replacementRange: first)
        #expect(!workspace.canCloseImmediately)
        workspace.editor.insertText("2", replacementRange: last)
        workspace.editor.insertText("1", replacementRange: last)
        #expect(!workspace.canCloseImmediately)
        workspace.editor.insertText(original, replacementRange: first)
        #expect(workspace.canCloseImmediately)
    }
}
