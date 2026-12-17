import AppKit

enum ScriptAction: Hashable {
    case open, execute, trash

    var title: String {
        switch self {
        case .open: "Open"
        case .execute: "Execute"
        case .trash: "Delete"
        }
    }

    var symbol: String {
        switch self {
        case .open: "doc.text"
        case .execute: "play.fill"
        case .trash: "trash"
        }
    }
}

@MainActor
enum ScriptDialogs {
    static func confirmTrash(_ file: ScriptFile) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Move “\(file.url.lastPathComponent)” to the Trash?"
        alert.informativeText = "You can recover the file from the Trash."
        let cancel = alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Move to Trash").hasDestructiveAction = true
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        cancel.keyEquivalent = "\r"
        // NSAlert maps Escape to a button titled Cancel as well.
        return alert.runModal() == .alertSecondButtonReturn
    }

    static func offerEditor(_ file: ScriptFile) -> Bool {
        let alert = NSAlert()
        alert.messageText = "“\(file.url.lastPathComponent)” has unsaved changes."
        alert.informativeText = "Save or discard your edits in the editor before moving this script to the Trash."
        alert.addButton(withTitle: "Return to Editor")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}
