/// Emits at most one action per key press, even if a blocked press starts repeating
/// after the block lifts. Always forward releases to reset the pressed state.
struct ShortcutActivation {
    enum Action { case toggle, stopRecording, none }
    private var isDown = false

    mutating func handle(pressed: Bool, recording: Bool, blocked: Bool) -> Action {
        defer { isDown = pressed }
        guard pressed, !isDown else { return .none }
        if recording { return .stopRecording }
        return blocked ? .none : .toggle
    }
}
