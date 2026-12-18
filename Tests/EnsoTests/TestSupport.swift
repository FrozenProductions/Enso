import Foundation
import Testing

@testable import Enso

func withTemporaryDirectory<T>(_ body: (URL) throws -> T) throws -> T {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { removeTemporaryDirectory(directory) }
    return try body(directory)
}

@MainActor
func withTemporaryDirectory<T>(_ body: @MainActor (URL) async throws -> T) async throws -> T {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { removeTemporaryDirectory(directory) }
    return try await body(directory)
}

private func removeTemporaryDirectory(_ directory: URL) {
    do { try FileManager.default.removeItem(at: directory) } catch { Issue.record(error) }
}

func withTemporaryStore(_ body: (ScriptStore) throws -> Void) throws {
    try withTemporaryDirectory { directory in
        try body(ScriptStore(directory: directory))
    }
}

@MainActor
func withTemporaryStore(_ body: @MainActor (ScriptStore) async throws -> Void) async throws {
    try await withTemporaryDirectory { directory in
        try await body(ScriptStore(directory: directory))
    }
}

func withTemporaryDefaults(_ body: (UserDefaults) throws -> Void) throws {
    let name = "EnsoTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults)
}

@MainActor
func withTemporaryDefaults(_ body: @MainActor (UserDefaults) async throws -> Void) async throws {
    let name = "EnsoTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    try await body(defaults)
}

@MainActor
func waitUntil(timeout: Duration = .seconds(2), _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Condition not met within \(timeout)")
}
