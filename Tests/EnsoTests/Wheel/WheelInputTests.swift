import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

@Test func wheelKeyRouting() {
    let cases: [(Int, NSEvent.ModifierFlags, Bool, WheelKeyCommand?)] = [
        (kVK_Tab, [], false, .step(backward: false)),
        (kVK_Tab, .shift, false, .step(backward: true)),
        (kVK_Tab, .control, false, nil),
        (kVK_Space, [], false, .activate),
        (kVK_Return, .shift, false, .activate),
        (kVK_ANSI_KeypadEnter, .numericPad, false, .activate),
        (kVK_Return, .command, false, nil),
        (kVK_Escape, [], false, .cancel),
        (kVK_Escape, .command, true, .cancelDrag),
        (kVK_Tab, [], true, .consume),
    ]
    for (code, flags, dragging, expected) in cases {
        #expect(WheelKeyCommand.classify(UInt16(code), flags: flags, dragging: dragging) == expected)
    }
}

@Test func wheelReleaseRespectsPressAndDrag() {
    let file = wheelTestScripts(1)[0]
    var input = WheelInputState.pressed(.file(file))
    #expect(input.dragSource(command: false, dragging: false) == nil)
    #expect(input.dragSource(command: true, dragging: false) == file)
    #expect(input.dragSource(command: false, dragging: true) == file)
    #expect(input.release(over: nil, insideRing: false, dragging: file) == .drop(file))
    #expect(!input.isClicking)
    #expect(input.release(over: nil, insideRing: false, dragging: nil) == .ignore)
    input = .pressed(.scripts)
    #expect(input.release(over: .settings, insideRing: true, dragging: nil) == .ignore)
    input = .pressed(.settings)
    #expect(input.release(over: .settings, insideRing: true, dragging: nil) == .activate(.settings))
    input = .pressed(nil)
    #expect(input.release(over: nil, insideRing: true, dragging: nil) == .ignore)
    input = .pressed(.scripts)
    #expect(input.release(over: nil, insideRing: false, dragging: nil) == .dismiss)
}

@Test @MainActor func dragTurnsPageAndEscapeRestoresOriginalOrder() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        try await withTemporaryStore { store in
            for index in 0...ScriptPage.capacity { _ = try store.create("", named: "Item \(index)") }
            let environment = AppEnvironment(defaults: defaults, store: store)
            try await environment.library.refresh()
            let original = environment.library.files
            let panel = WheelPanel(environment: environment, waitForPageTurn: {})
            panel.showScripts(returning: true)
            @MainActor func send(_ type: NSEvent.EventType, angle: Double) throws {
                let icon = WheelGeometry.iconCenter(angle: angle, size: panel.ringFrame.width)
                let point = CGPoint(x: WheelMetrics.panelInset + icon.x, y: panel.frame.height - WheelMetrics.panelInset - icon.y)
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                panel.sendEvent(event)
            }
            try send(.leftMouseDown, angle: 0)
            try send(.leftMouseDragged, angle: 90)
            try await waitUntil { panel.scriptReturn.page == 1 }
            let escape = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, characters: "\u{1B}",
                charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: UInt16(kVK_Escape)))
            panel.sendEvent(escape)
            #expect(panel.scriptReturn.page == 0)
            #expect(!panel.blocksShortcut)
            #expect(environment.library.files == original)
        }
    }
}
