import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

/// Exercise the application event target without taking over a system shortcut.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_TEST_CARBON"] == "1"))
@MainActor func carbonRoutesHotKeyEventsToTheirOwner() async throws {
    _ = NSApplication.shared
    let first = CarbonShortcutRegistrar()
    let second = CarbonShortcutRegistrar()
    defer {
        first.removeHandler()
        second.removeHandler()
    }
    var received: [Bool] = []
    try #require(first.installHandler { received.append($0) } == noErr)
    try #require(second.installHandler { _ in Issue.record("Received another handler’s event") } == noErr)
    for kind in [kEventHotKeyPressed, kEventHotKeyReleased] {
        var event: EventRef?
        let status = CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kind), GetCurrentEventTime(), 0, &event)
        try #require(status == noErr)
        let hotKey = try #require(event)
        defer { ReleaseEvent(hotKey) }
        var id = first.id
        let result = SetEventParameter(
            hotKey, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            MemoryLayout<EventHotKeyID>.size, &id)
        try #require(result == noErr)
        #expect(SendEventToEventTarget(hotKey, GetApplicationEventTarget()) == noErr)
    }
    try await waitUntil { received.count == 2 }
    #expect(received == [true, false])
}
