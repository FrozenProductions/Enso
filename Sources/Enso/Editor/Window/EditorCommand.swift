import AppKit
import Carbon.HIToolbox

enum EditorCommand: Equatable {
    case execute, save, saveCopy, find, replace, goToLine, next, previous, lineNumbers, wrapping
    case closePanel, previousFromField
    case moveLine(up: Bool), comment, selectLine, duplicate, delete

    static func classify(code: UInt16, key: String?, flags: NSEvent.ModifierFlags) -> Self? {
        let modifiers = flags.intersection([.command, .shift, .control, .option])
        switch (modifiers, Int(code)) {
        case (.command, kVK_Return), (.command, kVK_ANSI_KeypadEnter): return .execute
        case ([], kVK_Escape): return .closePanel
        case (.shift, kVK_Return): return .previousFromField
        case (.option, kVK_UpArrow): return .moveLine(up: true)
        case (.option, kVK_DownArrow): return .moveLine(up: false)
        default: break
        }
        switch (modifiers, key?.lowercased()) {
        case (.command, "p"): return .goToLine
        case (.command, "f"): return .find
        case ([.command, .option], "f"): return .replace
        case (.command, "g"): return .next
        case ([.command, .shift], "g"): return .previous
        case (.command, "/"): return .comment
        case (.command, "l"): return .selectLine
        case ([.command, .shift], "d"): return .duplicate
        case ([.command, .shift], "k"): return .delete
        default: return nil
        }
    }

    @MainActor
    static func menu(_ action: Selector?) -> Self? {
        switch action {
        case #selector(ScriptWindow.executeScript(_:)): .execute
        case #selector(ScriptWindow.saveScript(_:)): .save
        case #selector(ScriptWindow.saveCopy(_:)): .saveCopy
        case #selector(ScriptWindow.toggleFind(_:)): .find
        case #selector(ScriptWindow.toggleReplace(_:)): .replace
        case #selector(ScriptWindow.toggleGoToLine(_:)): .goToLine
        case #selector(ScriptWindow.findNext(_:)): .next
        case #selector(ScriptWindow.findPrevious(_:)): .previous
        case #selector(ScriptWindow.toggleLineNumbers(_:)): .lineNumbers
        case #selector(ScriptWindow.toggleWrapping(_:)): .wrapping
        default: nil
        }
    }
}
