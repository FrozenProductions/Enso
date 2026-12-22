import AppKit
import Testing

@testable import Enso

@Test func wheelReturnPolicyPreservesVisiblePagesAndSkipsStaleRequests() {
    var state = WheelPresentationState()
    #expect(state.dismissOnResign(pinned: false))
    #expect(!state.dismissOnResign(pinned: true))
    state.awaitingReturn = true
    #expect(!state.dismissOnResign(pinned: false))
    #expect(state.returnTarget(reopened: true, visible: false, blocked: false) == .skip)
    #expect(state.returnTarget(reopened: false, visible: false, blocked: true) == .skip)
    #expect(state.returnTarget(reopened: false, visible: false, blocked: false) == .home)
    state.beginDismissal()
    #expect(state.returnTarget(reopened: false, visible: true, blocked: false) == .preserveVisible)
    state.awaitingReturn = false
    let first = state.dismissalID
    state.endDismissal()
    state.beginDismissal()
    #expect(state.dismissalID != first)
    for opening in [true, false] {
        state.beginMorph(opening: opening)
        state.beginDismissal()
        state.endDismissal()
        #expect(state.isMorphing)
        #expect(!state.dismissOnResign(pinned: false))
        #expect(state.returnTarget(reopened: false, visible: true, blocked: false) == .skip)
        state.finishMorph()
        #expect(state.dismissOnResign(pinned: false))
    }
}

@Test func editorReturnDestinationIsConsumedOnce() {
    var state = WheelPresentationState()
    #expect(state.takeEditorTarget() == nil)
    let file = wheelTestScripts(8)[7]
    state.editorTarget = ScriptReturn(screen: .scriptActions(file, page: 1), showsFocus: true)
    let target = state.takeEditorTarget()
    #expect(target?.page == 1 && target?.selected == file && target?.showsFocus == true)
    #expect(state.takeEditorTarget() == nil)
    state.editorTarget = ScriptReturn(screen: .scripts, showsFocus: false)
    #expect(state.takeEditorTarget()?.page == nil)
}

@Test @MainActor func quitRechecksEarlierWindowsAfterLaterConfirmation() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        var prompts = UserPrompts()
        var decisions = 0
        weak var first: ScriptWorkspace?
        prompts.changes = { _, _ in
            decisions += 1
            if decisions == 2 { first?.editor.insertText("!", replacementRange: NSRange(0..<0)) }
            return .discard
        }
        let environment = AppEnvironment(defaults: defaults, prompts: prompts)
        let tour = ScriptWorkspace(environment: environment)
        let editor = ScriptWorkspace(environment: environment)
        first = tour
        for workspace in [tour, editor] {
            workspace.editor.insertText("draft", replacementRange: NSRange(0..<0))
        }
        #expect(await WindowCoordinator.confirmQuit([tour, editor]) == false)
        #expect(decisions == 2)
        #expect(await WindowCoordinator.confirmQuit([tour, editor]))
    }
}

@Test @MainActor func cancelledQuitRepliesOnceAndKeepsDraft() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        var prompts = UserPrompts()
        prompts.changes = { _, _ in .cancel }
        let windows = WindowCoordinator(environment: AppEnvironment(defaults: defaults, prompts: prompts)) { _ in }
        let workspace = windows.editor.workspace
        #expect(windows.requestQuit { _ in Issue.record("Unexpected reply") } == .terminateNow)
        workspace.editor.insertText("draft", replacementRange: NSRange(0..<0))
        var replies: [Bool] = []
        #expect(windows.requestQuit { replies.append($0) } == .terminateLater)
        #expect(windows.requestQuit { replies.append($0) } == .terminateLater)
        try await waitUntil { !windows.confirmingQuit }
        #expect(replies == [false])
        #expect(!workspace.canCloseImmediately)
    }
}

@Test @MainActor func trashRechecksChangesMadeDuringConfirmation() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        try await withTemporaryDirectory { directory in
            var store = ScriptStore(directory: directory, orderDefaults: defaults)
            store.moveToTrash = { _ in Issue.record("Trashed a modified file") }
            let url = try store.create("original", named: "Test")
            let file = try #require(store.list().first)
            var prompts = UserPrompts()
            weak var workspace: ScriptWorkspace?
            var offers = 0
            prompts.confirmTrash = { _ in
                workspace?.editor.insertText("!", replacementRange: NSRange(0..<0))
                return true
            }
            prompts.offerEditor = { _ in offers += 1; return false }
            let environment = AppEnvironment(defaults: defaults, store: store, prompts: prompts)
            let windows = WindowCoordinator(environment: environment) { _ in }
            workspace = windows.editor.workspace
            try #require(await windows.editor.workspace.open(file))
            await windows.trash(file)
            #expect(offers == 1)
            #expect(workspace?.blocksTrash(of: url) == true)
            #expect(try store.read(url) == "original")
        }
    }
}

@Test @MainActor func switchingDocumentsRejectsStaleDiscard() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        try await withTemporaryDefaults { defaults in
            var prompts = UserPrompts()
            weak var active: ScriptWorkspace?
            prompts.changes = { _, _ in
                active?.editor.insertText("new ", replacementRange: NSRange(0..<0))
                return .discard
            }
            let workspace = ScriptWorkspace(environment: AppEnvironment(defaults: defaults, store: store, prompts: prompts))
            active = workspace
            try #require(await workspace.open())
            workspace.editor.insertText("draft", replacementRange: NSRange(0..<0))
            #expect(await workspace.open(draft: "other") == false)
            #expect(workspace.editor.string == "new draft")
            #expect(!workspace.canCloseImmediately)
        }
    }
}

@Test @MainActor func cancelledFilePickerLeavesCurrentEditorAlone() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        var prompts = UserPrompts()
        var picked = 0
        prompts.chooseScript = { _ in picked += 1; return nil }
        let windows = WindowCoordinator(environment: AppEnvironment(defaults: defaults, prompts: prompts)) { _ in }
        let workspace = windows.editor.workspace
        workspace.editor.insertText("draft", replacementRange: NSRange(0..<0))
        await windows.openFromMenu(chooseFile: true)
        #expect(picked == 1)
        #expect(workspace.editor.string == "draft")
        #expect(!windows.editor.window.isVisible)
    }
}

@Test @MainActor func cancellingAPendingReturnDoesNotShowWheel() async throws {
    _ = NSApplication.shared
    let wheel = WheelPanel()
    let source = NSWindow()
    wheel.presentation.returnAfterClosing(source, to: wheel) { _ in }
    #expect(wheel.presentation.state.awaitingReturn)
    wheel.presentation.cancelReturn()
    await Task.yield()
    #expect(!wheel.presentation.state.awaitingReturn)
    #expect(!wheel.isVisible)
}

@Test @MainActor func conflictDuringCloseReportsFailureAndOffersCopy() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        try await withTemporaryStore { store in
            let url = try store.create("disk", named: "Script")
            let file = try #require(store.list().first)
            var prompts = UserPrompts()
            prompts.changes = { _, _ in .save }
            var reports = 0
            prompts.report = { error, _ in
                #expect(error as? ScriptStore.Failure == .changed)
                reports += 1
            }
            let workspace = ScriptWorkspace(environment: AppEnvironment(defaults: defaults, store: store, prompts: prompts))
            try #require(await workspace.open(file))
            workspace.editor.insertText("draft", replacementRange: NSRange(0..<4))
            try "external".write(to: url, atomically: true, encoding: .utf8)
            #expect(await workspace.confirmChanges() == false)
            #expect(reports == 1)
            #expect(workspace.naming == .copy)
            #expect(workspace.editor.string == "draft")
            #expect(try store.read(url) == "external")
        }
    }
}
