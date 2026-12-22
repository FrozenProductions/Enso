import AppKit

/// Snapshot the destination at open time. The user can summon a different wheel
/// while the editor is open or switch files from the menu.
struct ScriptReturn: Equatable {
    let page: Int?
    let selected: ScriptFile?
    let showsFocus: Bool

    init(screen: WheelScreen, showsFocus: Bool) {
        self.showsFocus = showsFocus
        switch screen {
        case .library(let library): (page, selected) = (library.index, nil)
        case .scriptActions(let file, let index): (page, selected) = (index, file)
        default: (page, selected) = (nil, nil)
        }
    }
}

struct WheelPresentationState {
    enum Phase { case idle, dismissing, openingEditor, returningFromEditor }
    enum Return { case home, preserveVisible, skip }

    private(set) var phase = Phase.idle
    private(set) var dismissalID = 0
    var awaitingReturn = false
    var editorTarget: ScriptReturn?
    var isMorphing: Bool { phase == .openingEditor || phase == .returningFromEditor }

    mutating func beginDismissal() {
        guard phase == .idle else { return }
        dismissalID += 1
        phase = .dismissing
    }

    mutating func endDismissal() {
        // AppKit orders the wheel out during the opening morph too.
        if phase == .dismissing { phase = .idle }
    }

    mutating func beginMorph(opening: Bool) {
        phase = opening ? .openingEditor : .returningFromEditor
    }

    mutating func finishMorph() {
        if isMorphing { phase = .idle }
    }

    func dismissOnResign(pinned: Bool) -> Bool {
        phase == .idle && !pinned && !awaitingReturn
    }

    func returnTarget(reopened: Bool, visible: Bool, blocked: Bool) -> Return {
        guard !reopened, !blocked, !isMorphing else { return .skip }
        return visible ? .preserveVisible : .home
    }

    mutating func takeEditorTarget() -> ScriptReturn? {
        defer { editorTarget = nil }
        return editorTarget
    }
}

@MainActor
final class WheelPresentation {
    var state = WheelPresentationState()
    private var pendingReturn: Task<Void, Never>?

    deinit { pendingReturn?.cancel() }

    func cancelReturn() {
        pendingReturn?.cancel()
        pendingReturn = nil
        state.awaitingReturn = false
    }

    func returnAfterClosing(_ window: NSWindow, to wheel: WheelPanel, onSelect: @escaping (WheelOption) -> Void) {
        cancelReturn()
        state.awaitingReturn = true
        pendingReturn = Task { [weak self, weak window, weak wheel] in
            // The last regular window switches the app to accessory mode after windowWillClose.
            guard !Task.isCancelled else { return }
            if NSApp.activationPolicy() == .accessory && NSApp.isActive {
                for await _ in NotificationCenter.default.notifications(named: NSApplication.didResignActiveNotification) {
                    break
                }
            }
            guard !Task.isCancelled, let self, let wheel else { return }
            pendingReturn = nil
            state.awaitingReturn = false
            switch state.returnTarget(reopened: window?.isVisible == true, visible: wheel.isVisible,
                                      blocked: wheel.blocksShortcut) {
            case .skip: break
            case .home: wheel.present(startingAt: .home, onSelect: onSelect)
            case .preserveVisible: wheel.resumeVisibleWheel()
            }
        }
    }

    func focusEditor(from wheel: WheelPanel) {
        cancelReturn()
        if state.phase == .openingEditor { wheel.orderOut(nil) } else { wheel.dismiss() }
    }

    func transition(_ editor: EditorWindow, wheel: WheelPanel, returning target: ScriptReturn? = nil) {
        cancelReturn()
        let opening = target == nil
        let window = editor.window
        let duration = wheel.motion.duration
        let animated = duration > 0 && !window.isMiniaturized && (!opening || !window.isVisible)
        state.beginMorph(opening: opening)
        if let target {
            wheel.restoreScripts(target)
        } else if animated {
            window.alphaValue = 0
            editor.activateEditor()
        }
        guard animated else {
            if opening {
                state.finishMorph()
                editor.focusEditor()
            } else {
                // AppKit still has to relinquish the closing editor's key status.
                DispatchQueue.main.async { wheel.finishReturn() }
            }
            return
        }
        editor.hideBackdrop()
        let morph = EditorMorph(wheel: wheel, editor: window, opening: opening, duration: duration)
        morph.run { [self] in
            if opening {
                editor.focusEditor()
                wheel.alphaValue = 1
                state.finishMorph()
            } else {
                wheel.finishReturn()
            }
        }
    }
}
