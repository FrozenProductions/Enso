import Foundation
import Testing

@testable import Enso

private func withStore(_ body: (ScriptStore) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    let store = ScriptStore(directory: directory)
    defer {
        do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
    }
    try body(store)
}

@Test func scriptLifecycle() throws {
    try withStore { store in
        #expect(try store.list().isEmpty)
        let first = try store.create("print('🌙')", named: " Moon.luau ")
        let reopened = ScriptStore(directory: store.directory)
        #expect(try reopened.list().map(\.name) == ["Moon"])
        #expect(try reopened.read(first) == "print('🌙')")
        let full = "An intentionally long name with café and a moon 🌙"
        let renamed = try reopened.rename(first, to: full + ".luau")
        #expect(renamed.lastPathComponent == full + ".luau")
        #expect(!FileManager.default.fileExists(atPath: first.path))
        try reopened.update("return 2", at: renamed, original: "print('🌙')")
        #expect(try store.read(renamed) == "return 2")
        #expect(try store.list().map(\.name) == [full])
    }
}

@Test func scriptSafeguards() throws {
    try withStore { store in
        let first = try store.create("first", named: "Untitled")
        #expect(try store.availableName() == "Untitled 2")
        let second = try store.create("second", named: "Other")
        for invalid in ["", "  ", "../escape", "a/b", ".hidden", "a:b"] {
            #expect(throws: ScriptStore.Failure.invalidName) { try store.create("bad", named: invalid) }
        }
        #expect(throws: ScriptStore.Failure.duplicate) { try store.create("bad", named: "untitled") }
        #expect(throws: ScriptStore.Failure.duplicate) { try store.rename(second, to: "Untitled") }
        #expect(throws: ScriptStore.Failure.changed) { try store.update("lost", at: first, original: "old") }
        #expect(try store.read(first) == "first")
        #expect(try store.read(second) == "second")
    }
}

@Test func availableNameSkipsEntriesOutsideTheLibrary() throws {
    try withStore { store in
        let directory = store.directory
        try FileManager.default.createDirectory(
            at: directory.appending(component: "Untitled 2.luau"), withIntermediateDirectories: true)
        try Data().write(to: directory.appending(component: "Untitled.LUAU"))
        try FileManager.default.createSymbolicLink(
            at: directory.appending(component: "Untitled 3.luau"),
            withDestinationURL: directory.appending(component: "missing"))

        #expect(try store.list().isEmpty)
        let name = try store.availableName()
        #expect(name == "Untitled 4")
        _ = try store.create("return 1", named: name)
    }
}

@Test func libraryShowsRecentScriptsFirst() throws {
    try withStore { store in
        let older = try store.create("one", named: "Alpha")
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: older.path)
        _ = try store.create("two", named: "Beta")
        try Data().write(to: store.directory.appending(component: "notes.txt"))
        #expect(try store.list().map(\.name) == ["Beta", "Alpha"])
        try store.update("edited", at: older, original: "one")
        #expect(try store.list().map(\.name) == ["Alpha", "Beta"])
    }
}

@Test func namingDraftDoesNotCreateFile() throws {
    try withStore { store in
        let target = try store.destination("  Evening.luau ")
        #expect(target.lastPathComponent == "Evening.luau")
        #expect(try store.list().isEmpty)
        let saved = try store.create("return 1", named: "Evening")
        #expect(saved == target)
        #expect(throws: ScriptStore.Failure.duplicate) { try store.destination("evening") }
    }
}


@Test func libraryRenameAndTrashCheckDirectoryEntry() throws {
    try withStore { store in
        let url = try store.create("unchanged", named: "Moon")
        let first = try #require(store.list().first)
        #expect(try store.rename(first, to: " Moon.LUAU ") == url)
        let outside = store.directory.deletingLastPathComponent().appending(component: UUID().uuidString + ".luau")
        try Data("outside".utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        var guardStore = store
        var attempted = [URL]()
        guardStore.moveToTrash = { attempted.append($0); throw CocoaError(.fileWriteNoPermission) }
        #expect(throws: ScriptStore.Failure.unavailable) {
            try guardStore.trash(ScriptFile(url: outside, modified: .now))
        }
        // Keep the original inode alive while replacing its directory entry.
        try FileManager.default.moveItem(at: url, to: store.directory.appending(component: "backup.txt"))
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: outside)
        #expect(throws: ScriptStore.Failure.unavailable) { try guardStore.trash(first) }
        #expect(throws: ScriptStore.Failure.unavailable) { try guardStore.rename(first, to: "Night") }
        try FileManager.default.removeItem(at: url)
        _ = try store.create("replacement", named: "Moon")
        #expect(throws: ScriptStore.Failure.unavailable) { try guardStore.trash(first) }
        #expect(attempted.isEmpty)
        let fresh = try #require(store.list().first)
        #expect(throws: CocoaError.self) { try guardStore.trash(fresh) }
        #expect(attempted.map(\.standardizedFileURL) == [url.standardizedFileURL])
        #expect(try store.read(url) == "replacement")
        let fakeTrash = store.directory.appending(component: "trash-fixture")
        guardStore.moveToTrash = { try FileManager.default.moveItem(at: $0, to: fakeTrash) }
        try guardStore.trash(fresh)
        #expect(try store.list().isEmpty)
        #expect(try store.read(fakeTrash) == "replacement")
        #expect(try store.read(outside) == "outside")
    }
}

@Test func libraryCaseOnlyRenameNeverOverwrites() throws {
    try withStore { store in
        let original = try store.create("keep", named: "Case")
        let item = try #require(store.list().first)
        do {
            let renamed = try store.rename(item, to: "case")
            #expect(try store.list().map(\.name) == ["case"])
            #expect(try store.read(renamed) == "keep")
        } catch ScriptStore.Failure.caseOnly {
            #expect(try store.list().map(\.name) == ["Case"])
            #expect(try store.read(original) == "keep")
        }
    }
}

@Test func customOrderSurvivesEditsAndRename() throws {
    try withStore { store in
        defer { UserDefaults.standard.removeObject(forKey: "scriptOrder." + store.directory.standardizedFileURL.path) }
        _ = try store.create("one", named: "One")
        let two = try store.create("two", named: "Two")
        store.saveOrder(try store.list().sorted { $0.name < $1.name })
        try store.update("edited", at: two, original: "two")
        _ = try store.rename(two, to: "Renamed")
        _ = try store.create("three", named: "Three")
        let reopened = ScriptStore(directory: store.directory)
        #expect(try reopened.list().map(\.name) == ["One", "Renamed", "Three"])
    }
}
