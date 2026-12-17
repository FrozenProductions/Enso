import AppKit
import Foundation
import Testing

@testable import Enso

@Test func editorMorphEndpoints() {
    let wheel = CGRect(x: 80, y: 120, width: 368, height: 368)
    let editor = CGRect(x: 0, y: 0, width: 840, height: 560)
    let start = MorphShape(ring: wheel, destination: editor, progress: 0)
    #expect(start.rect == wheel)
    #expect(!start.path.contains(CGPoint(x: wheel.midX, y: wheel.midY), using: .evenOdd))
    #expect(start.path.contains(CGPoint(x: wheel.midX + 100, y: wheel.midY), using: .evenOdd))
    let end = MorphShape(ring: wheel, destination: editor, progress: 1)
    #expect(end.rect == editor)
    #expect(end.path.contains(CGPoint(x: editor.midX, y: editor.midY), using: .evenOdd))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_WINDOW_TESTS"] == "1"))
@MainActor func editorTakesFocusAfterMorph() async throws {
    let app = NSApplication.shared
    let policy = app.activationPolicy()
    let configured = policy == .accessory || app.setActivationPolicy(.accessory)
    defer { app.setActivationPolicy(policy) }
    let panel = WheelPanel()
    let store = ScriptStore(directory: FileManager.default.temporaryDirectory.appending(component: UUID().uuidString))
    let editor = EditorWindow(wheel: panel, store: store)
    let file = try store.create("return 1", named: "Focus")
    defer {
        panel.orderOut(nil)
        do { try FileManager.default.removeItem(at: store.directory) } catch { Issue.record(error) }
    }
    panel.present { _ in }
    editor.present(ScriptFile(url: file, modified: .now))
    let window = try #require(NSApp.windows.first { $0 is ScriptWindow && $0.title == file.lastPathComponent })
    defer { window.close() }
    for _ in 0..<100 {
        if !panel.isMorphing && NSApp.isActive && window.isKeyWindow { break }
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(!panel.isMorphing)
    #expect(!panel.isVisible)
    #expect(window.firstResponder is LuauTextView)
    #expect(window.alphaValue == 1)
    withExtendedLifetime(editor) {}
    try #require(configured, "This test needs a macOS session that allows accessory app activation.")
    #expect(NSApp.isActive)
    #expect(window.isKeyWindow)
}

@Test @MainActor func scriptEditsTrackSavedUTF8Bytes() throws {
    _ = NSApplication.shared
    let store = ScriptStore(directory: FileManager.default.temporaryDirectory.appending(component: UUID().uuidString))
    let original = "caf\u{E9}"
    let edited = "cafe\u{301}"
    let url = try store.create(original, named: "Unicode")
    defer {
        do { try FileManager.default.removeItem(at: store.directory) } catch { Issue.record(error) }
    }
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


@Test @MainActor func libraryActionsPreserveDraftAndSelection() throws {
    _ = NSApplication.shared
    let store = ScriptStore(directory: FileManager.default.temporaryDirectory.appending(component: UUID().uuidString))
    let url = try store.create("disk", named: "Moon")
    defer { try? FileManager.default.removeItem(at: store.directory) }
    let item = try #require(store.list().first)
    let otherURL = try store.create("second", named: "Other")
    let other = try #require(store.list().first { $0.url.standardizedFileURL == otherURL.standardizedFileURL })
    let workspace = ScriptWorkspace(store: store)
    #expect(try workspace.openDocument(item) { true })
    workspace.editor.insertText("draft", replacementRange: NSRange(location: 0, length: 4))
    workspace.editor.setSelectedRange(NSRange(location: 1, length: 2))
    #expect(workspace.blocksTrash(of: url))
    #expect(!workspace.blocksTrash(of: otherURL))
    #expect(try workspace.openDocument(item) { Issue.record("Prompted on same script"); return false })
    #expect(try workspace.openDocument(other) { false } == false)
    try Data([0xff]).write(to: otherURL)
    #expect(throws: (any Error).self) {
        try workspace.openDocument(other) { Issue.record("Prompted before checking readability"); return true }
    }
    try Data("readable".utf8).write(to: otherURL)
    #expect(throws: (any Error).self) {
        try workspace.openDocument(other) {
            // Simulate the other file disappearing while a user considers Don't Save.
            try? FileManager.default.moveItem(at: otherURL, to: otherURL.appendingPathExtension("moved"))
            return true
        }
    }
    try FileManager.default.moveItem(at: otherURL.appendingPathExtension("moved"), to: otherURL)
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
    // Saving a renamed dirty document still compares against the original disk bytes.
    try "external".write(to: new, atomically: true, encoding: .utf8)
    #expect(throws: ScriptStore.Failure.changed) { try workspace.saveEdits() }
    #expect(workspace.blocksTrash(of: new))
    #expect(try store.read(new) == "external")
    try Data("second".utf8).write(to: otherURL)
    #expect(try workspace.openDocument(other) { true })
    #expect(workspace.editor.string == "second" && !workspace.blocksTrash(of: otherURL))
}
