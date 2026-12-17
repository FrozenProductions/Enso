import Testing

@testable import Enso

@Test(arguments: [
    (recording: false, blocked: false, action: ShortcutActivation.Action.toggle),
    (recording: true, blocked: false, action: .stopRecording),
    (recording: false, blocked: true, action: .none),
])
func shortcutOnlyActsOnFreshPress(recording: Bool, blocked: Bool, action: ShortcutActivation.Action) {
    var activation = ShortcutActivation()
    #expect(activation.handle(pressed: true, recording: recording, blocked: blocked) == action)
    #expect(activation.handle(pressed: true, recording: false, blocked: false) == .none)
    #expect(activation.handle(pressed: false, recording: false, blocked: false) == .none)
    #expect(activation.handle(pressed: true, recording: false, blocked: false) == .toggle)
}
