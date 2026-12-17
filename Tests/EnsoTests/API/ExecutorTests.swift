import Foundation
import Testing
import zlib

@testable import Enso

@Test func executorPayloadIsOneZlibStream() throws {
    let script = "print('🌙')\n\0"
    let expected = Array(("OpiumwareScript " + script).utf8)
    let payload = Array(try ExecutorSocket.payload(script))
    var bytes = [UInt8](repeating: 0, count: expected.count)
    var length = UInt(bytes.count)
    var consumed = UInt(payload.count)
    #expect(uncompress2(&bytes, &length, payload, &consumed) == Z_OK)
    #expect(consumed == payload.count)
    #expect(bytes == expected)
}

private actor LocalExecutor {
    var openPorts: Set<UInt16> = []
    private(set) var scripts: [String] = []

    func listen(on ports: Set<UInt16>) {
        openPorts = ports
    }

    func request(_ port: UInt16, _ script: String?) throws {
        guard openPorts.contains(port) else { throw POSIXError(.ECONNREFUSED) }
        if let script {
            scripts.append(script)
            if script == "fail" { throw POSIXError(.EPIPE) }
        }
    }
}

@MainActor
@Test func executorTracksAvailablePorts() async {
    let local = LocalExecutor()
    let executor = Executor { try await local.request($0, $1) }
    await executor.refresh()
    #expect(!executor.isAttached)
    await local.listen(on: [8420])
    await executor.refresh()
    #expect(executor.port == 8420)
    await local.listen(on: [8390, 8420])
    await executor.refresh()
    #expect(executor.port == 8420)
    await local.listen(on: [8390, 8391])
    await executor.refresh()
    #expect(executor.port == 8390)
    await local.listen(on: [])
    await executor.refresh()
    #expect(!executor.isAttached)
    #expect(await local.scripts.isEmpty)
}

@MainActor
@Test func executorDiscoversOnDemandWithoutReplayingFailedScripts() async throws {
    let local = LocalExecutor()
    let executor = Executor { try await local.request($0, $1) }
    await #expect(throws: ExecutorSocket.Failure.detached) { try await executor.execute("test") }
    await local.listen(on: [8392])
    await #expect(throws: ExecutorSocket.Failure.emptyScript) { try await executor.execute("  \n") }
    try await executor.execute("test")
    #expect(executor.port == 8392)
    await local.listen(on: [8394])
    try await executor.execute("moved")
    #expect(executor.port == 8394)
    await #expect(throws: POSIXError.self) { try await executor.execute("fail") }
    #expect(!executor.isAttached)
    await local.listen(on: [8393])
    try await executor.execute("next")
    #expect(executor.port == 8393)
    #expect(await local.scripts == ["test", "moved", "fail", "next"])
}
