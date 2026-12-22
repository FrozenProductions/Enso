import AppKit
import Testing

@testable import Enso

@Test @MainActor func libraryMutationsPublishInOrder() async throws {
    try await withTemporaryDefaults { defaults in
        try await withTemporaryDirectory { directory in
            var store = ScriptStore(directory: directory, orderDefaults: defaults)
            store.moveToTrash = { try FileManager.default.removeItem(at: $0) }
            let library = ScriptLibrary(store: store)
            try await library.refresh()
            let one = try await library.save("first", at: nil, name: "One", original: "")
            let two = try await library.save("second", at: nil, name: "Two", original: "")
            let before = library.files
            let saveOrder = library.saveOrder(before.sorted { $0.name < $1.name })
            let renamed = try await library.rename(one, to: "Changed", original: "first")
            try await saveOrder.value
            #expect(library.files.map(\.url) == [renamed, two])
            let old = try #require(library.files.first)
            _ = try await library.save("new", at: renamed, name: "Changed", original: "first")
            let current = try #require(library.files.first)
            #expect(try await library.read(current) == "new")
            await #expect(throws: ScriptStore.Failure.unavailable) { try await library.read(old) }
            try await library.trash(current)
            #expect(library.files.map(\.url) == [two])
            #expect(before.count == 2)
        }
    }
}

@Test @MainActor func editsDuringSaveRemainDirty() async throws {
    _ = NSApplication.shared
    try await withTemporaryStore { store in
        let workspace = ScriptWorkspace(store: store)
        try #require(await workspace.open(draft: "one"))
        workspace.beginNaming(.save)
        // Queue the edit for the first main-loop turn while the save awaits disk I/O.
        DispatchQueue.main.async {
            #expect(workspace.isBusy)
            workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
        }
        await workspace.commitName(save: true)
        #expect(workspace.canSave)
        #expect(workspace.editor.string == "two")
        let file = try #require(store.list().first)
        #expect(try store.read(file.url) == "one")
    }
}

private final class RejectingOrderDefaults: UserDefaults {
    override func set(_ value: Any?, forKey defaultName: String) {
        // Simulate a defaults domain that ignores the write.
    }
}

@Test @MainActor func rejectedOrderKeepsPublishedSnapshotAndQueueUsable() async throws {
    try await withTemporaryDirectory { directory in
        let defaults = try #require(RejectingOrderDefaults(suiteName: UUID().uuidString))
        let store = ScriptStore(directory: directory, orderDefaults: defaults)
        _ = try store.create("one", named: "One")
        _ = try store.create("two", named: "Two")
        let library = ScriptLibrary(store: store)
        try await library.refresh()
        let before = library.files
        let save = library.saveOrder(before.reversed())
        await #expect(throws: ScriptStore.Failure.orderNotSaved) { try await save.value }
        #expect(library.files == before)
        try await library.refresh()
        #expect(library.files == before)
    }
}

@Test(arguments: [false, true]) @MainActor func rejectedDropRestoresWheelOrder(dragAgain: Bool) async throws {
    try await withTemporaryDirectory { directory in
        let defaults = try #require(RejectingOrderDefaults(suiteName: UUID().uuidString))
        let store = ScriptStore(directory: directory, orderDefaults: defaults)
        _ = try store.create("one", named: "One")
        _ = try store.create("two", named: "Two")
        let library = ScriptLibrary(store: store)
        try await library.refresh()
        let navigation = WheelNavigation()
        let files = library.files
        navigation.showScripts(files)
        navigation.dragScript(files[0], to: .file(files[1]), at: .zero)
        navigation.finishReorder(commit: true) { navigation.persistOrder($0, in: library) }
        #expect(navigation.files != files)
        if dragAgain {
            navigation.dragScript(files[1], to: nil, at: .zero)
            try await waitUntil { navigation.reorder?.original == files }
            #expect(navigation.files != files)
            navigation.finishReorder(commit: false) { _ in Issue.record("Cancelled drag saved") }
        } else {
            try await waitUntil { navigation.files == files }
        }
        #expect(navigation.screen == .library(ScriptPage(files)))
    }
}
