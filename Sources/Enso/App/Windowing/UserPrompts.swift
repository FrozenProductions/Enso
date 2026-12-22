import AppKit
import UniformTypeIdentifiers

@MainActor
struct UserPrompts {
    enum Changes { case save, discard, cancel }

    var changes: @MainActor (String, NSWindow?) async -> Changes = { name, window in
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(name).luau”?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "Don’t Save")
        switch await Self.present(alert, in: window) {
        case .alertFirstButtonReturn: return .save
        case .alertThirdButtonReturn: return .discard
        default: return .cancel
        }
    }

    var chooseScript: @MainActor (URL) async -> URL? = { directory in
        let picker = NSOpenPanel()
        picker.directoryURL = directory
        picker.allowedContentTypes = [UTType(filenameExtension: "luau") ?? .plainText]
        picker.canChooseDirectories = false
        picker.resolvesAliases = true
        guard await picker.begin() == .OK else { return nil }
        return picker.url
    }

    var report: @MainActor (Error, NSWindow?) async -> Void = { error, window in
        _ = await Self.present(NSAlert(error: error), in: window)
    }

    private static func present(_ alert: NSAlert, in window: NSWindow?) async -> NSApplication.ModalResponse {
        // The nonactivating wheel and a hidden or minimized editor cannot host a usable sheet.
        guard let window, window.isVisible, !window.isMiniaturized, window.attachedSheet == nil else {
            return alert.runModal()
        }
        return await alert.beginSheetModal(for: window)
    }

    var failure: @MainActor (String, String) -> Void = { title, detail in
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
    var confirmTrash: @MainActor (ScriptFile) -> Bool = ScriptDialogs.confirmTrash
    var offerEditor: @MainActor (ScriptFile) -> Bool = ScriptDialogs.offerEditor
    var execution: @MainActor (NSWindow, String, Bool) async -> ExecutionPrompt.Choice = ExecutionPrompt.present
    var retryShortcut: @MainActor (Shortcut) -> Bool = { shortcut in
        let alert = NSAlert()
        alert.messageText = "Enso couldn’t register " + shortcut.label
        alert.informativeText = "Quit any older copy of Enso and retry, or choose another shortcut in Settings."
        alert.addButton(withTitle: "Retry")
        alert.addButton(withTitle: "Continue")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
