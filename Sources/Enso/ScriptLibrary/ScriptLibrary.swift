import Foundation
import os

/// The wheel reads an immutable value while the next disk operation is in flight.
@MainActor
final class ScriptLibrary {
    static let shared = ScriptLibrary(store: ScriptStore())
    private let store: ScriptStore
    private struct Snapshot: Sendable {
        var files: [ScriptFile] = []
        var directoryDate: Date?
        var scannedAt: ContinuousClock.Instant?
    }

    private var snapshot = Snapshot()
    var files: [ScriptFile] { snapshot.files }
    var hasLoaded: Bool { snapshot.scannedAt != nil }
    private var tail: Task<Void, Never>?

    init(store: ScriptStore) { self.store = store }

    var directory: URL { store.directory }

    /// Enqueue before suspending. Each job sees the snapshot published by its predecessor,
    /// even when the caller stops waiting for a refresh or a write.
    @discardableResult
    private func enqueue<Value: Sendable>(
        _ operation: @escaping @Sendable (ScriptStore, inout Snapshot) throws -> Value
    ) -> Task<Value, Error> {
        let previous = tail
        let job = Task {
            await previous?.value
            let (value, updated) = try await Task.detached(priority: .userInitiated) { [store, snapshot] in
                var snapshot = snapshot
                let value = try operation(store, &snapshot)
                return (value, snapshot)
            }.value
            snapshot = updated
            return value
        }
        tail = Task { _ = await job.result }
        return job
    }

    func refresh(force: Bool = true) async throws {
        try await enqueue { store, snapshot in
            try store.prepareDirectory()
            let date = try store.directoryDate()
            // In-place edits need not touch the directory. Bound reuse even if its date is unchanged.
            if !force, let date, snapshot.directoryDate == date, let scanned = snapshot.scannedAt,
               scanned.duration(to: .now) < .seconds(5) { return }
            let log = OSSignposter(subsystem: "frozenproductions.enso", category: "ScriptLibrary")
            let interval = log.beginInterval("Scan library")
            defer {
                let count = snapshot.files.count
                log.endInterval("Scan library", interval, "Files: \(count)")
            }
            snapshot = Snapshot(files: try store.list(), directoryDate: date, scannedAt: .now)
        }.value
    }

    func validate(_ file: ScriptFile) async throws {
        try await enqueue { store, _ in _ = try store.member(file) }.value
    }

    func read(_ file: ScriptFile) async throws -> String {
        try await load(file).1
    }

    func load(_ file: ScriptFile) async throws -> (ScriptFile, String) {
        try await enqueue { store, _ in
            let item = try store.member(file)
            return (item, try store.read(item.url))
        }.value
    }

    func availableName() async throws -> String {
        try await enqueue { store, _ in try store.availableName() }.value
    }

    func destination(_ name: String) async throws -> URL {
        try await enqueue { store, _ in try store.destination(name) }.value
    }

    func prepareDirectory() async throws {
        try await enqueue { store, _ in try store.prepareDirectory() }.value
    }

    func save(_ text: String, at url: URL?, name: String, original: String) async throws -> URL {
        try await change(replacing: url) { store in
            if let url {
                try store.update(text, at: url, original: original)
                return url
            }
            return try store.create(text, named: name)
        }
    }

    func rename(_ url: URL, to name: String) async throws -> URL {
        try await change(replacing: url) { try $0.rename(url, to: name) }
    }

    private func change(replacing url: URL?, write: @escaping @Sendable (ScriptStore) throws -> URL) async throws -> URL {
        try await enqueue { store, snapshot in
            let target = try write(store)
            snapshot.files.removeAll { $0.url == url || $0.url == target }
            // A successful write remains successful if an external process immediately moves it.
            do {
                snapshot.files.append(try store.member(ScriptFile(url: target, modified: .now)))
                snapshot.files = store.ordered(snapshot.files)
            } catch {
                NSLog("Couldn’t refresh saved script: %@", error.localizedDescription)
            }
            return target
        }.value
    }

    func trash(_ file: ScriptFile) async throws {
        try await enqueue { store, snapshot in
            try store.trash(file)
            snapshot.files.removeAll { $0.url == file.url }
        }.value
    }

    func saveOrder(_ order: [ScriptFile]) {
        enqueue { store, snapshot in
            store.saveOrder(order)
            snapshot.files = store.ordered(snapshot.files)
        }
    }
}
