import AppKit
import Testing

@testable import Enso

@Test @MainActor func executeDraftSavesBeforeSendingAndKeepsEditorOpen() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let workspace = ScriptWorkspace(store: store)
        workspace.onCloseAfterSaving = { Issue.record("Execution closed the editor") }
        try #require(await workspace.open(draft: "print(1)"))
        var sent: [String] = []
        await workspace.execute { _, needsName in
            #expect(needsName)
            return .save("Example")
        } send: { script in
            #expect(!workspace.canExecute)
            workspace.beginNaming(.rename)
            #expect(workspace.naming == nil)
            let saved = try store.read(store.directory.appending(component: "Example.luau"))
            #expect(saved == script)
            sent.append(script)
        }
        #expect(!workspace.canSave)
        #expect(workspace.notice?.result == .sent)
        await workspace.execute { _, _ in
            Issue.record("An unchanged file should not prompt")
            return .cancel
        } send: { sent.append($0) }
        #expect(sent == ["print(1)", "print(1)"])
    }
}

@Test @MainActor func executionUsesUnsavedBufferAndHonorsCancel() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let url = try store.create("disk", named: "Example")
        let workspace = ScriptWorkspace(store: store)
        try #require(await workspace.open(ScriptFile(url: url, modified: .now)))
        workspace.editor.insertText("edited", replacementRange: NSRange(location: 0, length: 4))
        var sent: [String] = []
        await workspace.execute(confirm: { _, _ in .cancel }, send: { sent.append($0) })
        #expect(sent.isEmpty && workspace.notice == nil)
        await workspace.execute { _, needsName in
            #expect(!needsName)
            return .skipSave
        } send: { sent.append($0) }
        #expect(sent == ["edited"])
        #expect(try store.read(url) == "disk")
        #expect(workspace.canSave)
        await workspace.execute(confirm: { _, _ in .save(nil) }) { _ in
            throw ExecutorSocket.Failure.detached
        }
        #expect(try store.read(url) == "edited")
        #expect(!workspace.canSave)
        #expect(workspace.notice?.result == .failure(ExecutorSocket.Failure.detached.localizedDescription))
    }
}

@Test @MainActor func executionStopsWhenSavingFails() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let url = try store.create("original", named: "Taken")
        let workspace = ScriptWorkspace(store: store)
        try #require(await workspace.open(draft: "draft"))
        await workspace.execute(confirm: { _, _ in .save("Taken") }) { _ in
            Issue.record("A failed save must stop execution")
        }
        #expect(workspace.notice?.isFailure == true)
        #expect(workspace.canSave && workspace.canExecute)
        #expect(try store.read(url) == "original")
    }
}

@Test @MainActor func commandReturnPresentsExecutionSheetForDraft() async throws {
    _ = NSApplication.shared
    let controller = EditorWindow(wheel: WheelPanel())
    let workspace = controller.workspace
    let window = try #require(workspace.window as? ScriptWindow)
    defer {
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
        window.close()
        withExtendedLifetime(controller) {}
    }
    workspace.editor.load("print(1)")
    let event = try #require(NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "\r",
        charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
    window.sendEvent(event)
    try await waitUntil { window.attachedSheet != nil }
    let sheet = try #require(window.attachedSheet)
    #expect(!workspace.canExecute)
    window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
    try await waitUntil { !workspace.isBusy }
    #expect(workspace.canSave && workspace.notice == nil)
    #expect(workspace.editor.string == "print(1)")
}
