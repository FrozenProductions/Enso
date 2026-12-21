import Foundation
import Observation

/// Tracks a reachable local listener for the wheel. A successful connection
/// alone cannot establish which process is listening.
@MainActor @Observable
final class Executor {
    static let shared = Executor()
    private(set) var port: UInt16?
    var isAttached: Bool { port != nil }
    private var isExecuting = false
    private var discovery: Task<Void, Never>?
    private let request: @Sendable (UInt16, String?) async throws -> Void

    init(request: @escaping @Sendable (UInt16, String?) async throws -> Void = ExecutorSocket.request) {
        self.request = request
    }

    var status: String {
        port.map { "Executor attached on port \($0)" } ?? "Executor disconnected"
    }

    func monitor() async throws {
        while !Task.isCancelled {
            await refresh()
            try await Task.sleep(for: .seconds(2))
        }
    }

    /// Shares one discovery task across callers and skips probes during a send.
    func refresh() async {
        guard !isExecuting else { return }
        if let discovery {
            await discovery.value
            return
        }
        let task = Task {
            defer { discovery = nil }
            let previous = port
            if let previous, await acceptsConnection(previous) { return }
            port = nil
            for candidate in ExecutorSocket.ports where candidate != previous {
                if await acceptsConnection(candidate) {
                    port = candidate
                    return
                }
            }
        }
        discovery = task
        await task.value
    }

    private func acceptsConnection(_ candidate: UInt16) async -> Bool {
        do {
            try await request(candidate, nil)
            return true
        } catch {
            // A refused connection is expected for unused ports in the local pool.
            return false
        }
    }

    /// Refreshes the listener before sending and rejects overlapping sends.
    /// Success means the write completed. Enso does not wait for an execution result.
    func execute(_ script: String) async throws {
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ExecutorSocket.Failure.emptyScript
        }
        guard !isExecuting else { throw ExecutorSocket.Failure.busy }
        // The listener may have moved since the last wheel refresh.
        await refresh()
        guard !isExecuting else { throw ExecutorSocket.Failure.busy }
        guard let port else { throw ExecutorSocket.Failure.detached }
        isExecuting = true
        defer { isExecuting = false }
        do {
            try await request(port, script)
        } catch {
            self.port = nil
            throw error
        }
    }
}
