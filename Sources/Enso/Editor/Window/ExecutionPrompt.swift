import AppKit

enum ExecutionPrompt {
    enum Choice {
        case save(String?), skipSave, cancel
    }

    @MainActor
    static func present(in window: NSWindow, name: String, needsName: Bool) async -> Choice {
        let alert = NSAlert()
        alert.messageText = "Save “\(name).luau” before executing?"
        alert.informativeText = "Execute Without Saving sends the current code and keeps your edits open."
        alert.addButton(withTitle: "Save & Execute")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "Execute Without Saving")
        let field = NSTextField(string: name)
        if needsName {
            field.setAccessibilityLabel("Script name")
            field.frame.size.width = 280
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
        }
        switch await alert.beginSheetModal(for: window) {
        case .alertFirstButtonReturn: return .save(needsName ? field.stringValue : nil)
        case .alertThirdButtonReturn: return .skipSave
        default: return .cancel
        }
    }
}
