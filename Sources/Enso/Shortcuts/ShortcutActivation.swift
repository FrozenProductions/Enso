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
