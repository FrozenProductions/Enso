import AppKit
import os
import Testing

@testable import Enso

@Test @MainActor func libraryMutationsPublishInOrderWithoutRescanning() async throws {
    try await withTemporaryDefaults { defaults in
        try await withTemporaryDirectory { directory in
            var store = ScriptStore(directory: directory, orderDefaults: defaults)
            store.moveToTrash = { try FileManager.default.removeItem(at: $0) }
            let scans = OSAllocatedUnfairLock(initialState: 0)
            store.onAccess = { access in
                #expect(!Thread.isMainThread)
                if access == .scan { scans.withLock { $0 += 1 } }
            }
            let library = ScriptLibrary(store: store)
            try await library.refresh()
            let one = try await library.save("first", at: nil, name: "One", original: "")
            let two = try await library.save("second", at: nil, name: "Two", original: "")
            let before = library.files
            library.saveOrder(before.sorted { $0.name < $1.name })
            let renamed = try await library.rename(one, to: "Changed")
            #expect(library.files.map(\.url) == [renamed, two])
            let old = try #require(library.files.first)
            _ = try await library.save("new", at: renamed, name: "Changed", original: "first")
            let current = try #require(library.files.first)
            #expect(try await library.read(current) == "new")
            await #expect(throws: ScriptStore.Failure.unavailable) { try await library.read(old) }
            try await library.trash(current)
            #expect(library.files.map(\.url) == [two])
            #expect(before.count == 2)
            #expect(scans.withLock { $0 } == 1)
        }
    }
}

@Test @MainActor func blockedScanDoesNotHoldUpPresentation() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { source in
        var store = source
        let scans = OSAllocatedUnfairLock(initialState: 0)
        let release = DispatchSemaphore(value: 0)
        store.onAccess = { access in
            guard access == .scan else { return }
            #expect(!Thread.isMainThread)
            scans.withLock { $0 += 1 }
            #expect(release.wait(timeout: .now() + 5) == .success)
        }
        let library = ScriptLibrary(store: store)
        let panel = WheelPanel(library: library)
        defer { panel.orderOut(nil) }
        panel.present(startingAt: .scriptList) { _ in }
        #expect(scans.withLock { $0 } == 0)
        try await waitUntil { scans.withLock { $0 } == 1 }
        #expect(!library.hasLoaded)
        release.signal()
        try await waitUntil { library.hasLoaded }
        panel.showScripts()
        try await library.refresh(force: false)
        #expect(scans.withLock { $0 } == 1)
    }
}

@Test @MainActor func editsDuringSaveRemainDirty() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { source in
        var store = source
        let writing = OSAllocatedUnfairLock(initialState: false)
        let release = DispatchSemaphore(value: 0)
        store.onAccess = { access in
            guard access == .write else { return }
            #expect(!Thread.isMainThread)
            writing.withLock { $0 = true }
            #expect(release.wait(timeout: .now() + 5) == .success)
        }
        let workspace = ScriptWorkspace(store: store)
        try #require(await workspace.open(draft: "one"))
        workspace.beginNaming(.save)
        let save = Task { await workspace.commitName(save: true) }
        try await waitUntil { writing.withLock { $0 } }
        workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
        #expect(!workspace.canCloseImmediately)
        release.signal()
        await save.value
        #expect(workspace.canSave)
        #expect(workspace.editor.string == "two")
        let file = try #require(source.list().first)
        #expect(try source.read(file.url) == "one")
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_LIBRARY_BENCHMARK"] == "1"))
@MainActor func signpostLargeLibraryScan() async throws {
    try await withTemporaryStore { store in
        try await Task.detached {
            try store.prepareDirectory()
            for index in 0..<5_000 {
                try Data().write(to: store.directory.appending(component: "Script \(index).luau"))
            }
        }.value
        let library = ScriptLibrary(store: store)
        let elapsed = try await ContinuousClock().measure { try await library.refresh() }
        #expect(library.files.count == 5_000)
        print("5,000-script scan: \(elapsed)")
    }
}
