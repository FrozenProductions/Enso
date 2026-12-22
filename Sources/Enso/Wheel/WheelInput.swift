import AppKit
import Carbon.HIToolbox

enum WheelKeyCommand: Equatable {
    case step(backward: Bool), activate, cancel, cancelDrag, consume

    static func classify(_ code: UInt16, flags: NSEvent.ModifierFlags, dragging: Bool = false) -> Self? {
        if dragging { return Int(code) == kVK_Escape ? .cancelDrag : .consume }
        guard flags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        switch Int(code) {
        case kVK_Tab: return .step(backward: flags.contains(.shift))
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: return .activate
        case kVK_Escape: return .cancel
        default: return nil
        }
    }
}

/// A press in the center or outside the wheel still needs a matching mouse-up.
enum WheelInputState {
    case idle, pressed(WheelOption?)

    enum Release: Equatable { case activate(WheelOption), drop(ScriptFile), dismiss, ignore }

    var isClicking: Bool {
        if case .pressed = self { return true }
        return false
    }

    func dragSource(command: Bool, dragging: Bool) -> ScriptFile? {
        guard case .pressed(.file(let file)) = self, dragging || command else { return nil }
        return file
    }

    mutating func release(over hit: WheelOption?, insideRing: Bool, dragging file: ScriptFile?) -> Release {
        guard case .pressed(let option) = self else { return .ignore }
        self = .idle
        if let file { return .drop(file) }
        if let hit, hit == option { return .activate(hit) }
        return insideRing ? .ignore : .dismiss
    }
}
