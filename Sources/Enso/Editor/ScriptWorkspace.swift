import AppKit
import Observation

@MainActor
@Observable
final class ScriptWorkspace {
    enum Naming { case save, rename, copy }

    let editor = LuauTextView(frame: .zero)
    let search: EditorSearch
    let goToLine: GoToLine
    private let library: ScriptStore
    private var store: ScriptStore
    private let preferences: EditorPreferences
    weak var window: NSWindow?
    var onCloseAfterSaving: (() -> Void)?
    private var original = ""
    private var url: URL?
    private var hasChosenName = false
    private(set) var name = "Untitled"
    private var hasUnsavedChanges = false
    var naming: Naming?
    var proposedName = ""
    var nameError: String?
    var canSave: Bool { hasUnsavedChanges || url == nil }

    init(store: ScriptStore = ScriptStore(), preferences: EditorPreferences = .shared) {
        self.preferences = preferences
        library = store
        self.store = store
        search = EditorSearch(editor: editor)
        goToLine = GoToLine(editor: editor)
        editor.configure()
        editor.onEdit = { [weak self] in
            guard let self else { return }
            search.scheduleRefresh()
            setEdited(!editor.string.utf8.elementsEqual(original.utf8))
        }
    }

    func open(_ file: ScriptFile? = nil, draft: String = "", onFailure: ((Error) -> Void)? = nil) -> Bool {
        do {
            return try openDocument(file, draft: draft, confirm: confirmChanges)
        } catch {
            if let onFailure { onFailure(error) } else { report(error) }
            return false
        }
    }

    func openDocument(_ file: ScriptFile?, from source: ScriptStore? = nil, draft: String = "", confirm: () -> Bool) throws -> Bool {
        let store = source ?? library
        if let file {
            let item = try store.member(file)
            if matches(item.url) { return true }
            // Read first: an unreadable destination must never cost the current draft.
            var text = try store.read(item.url)
            if hasUnsavedChanges {
                guard confirm() else { return false }
                // A modal save decision can outlive the destination file.
                text = try store.read(store.member(item).url)
            }
            url = item.url
            original = text
            setTitle(item.name)
        } else {
            guard confirm() else { return false }
            let title = try store.availableName()
            url = nil
            original = draft
            setTitle(title)
        }
        self.store = store
        naming = nil
        hasChosenName = file != nil
        search.close()
        goToLine.close()
        editor.load(original)
        setEdited(false)
        focus()
        return true
    }

    func matches(_ item: URL) -> Bool { url?.standardizedFileURL == item.standardizedFileURL }

    func blocksTrash(of item: URL) -> Bool { matches(item) && hasUnsavedChanges }

    func focus() {
        if goToLine.isVisible {
            goToLine.focus()
        } else if search.isVisible {
            search.focusFind()
        } else {
            window?.makeFirstResponder(editor)
        }
    }

    func beginNaming(_ action: Naming) {
        proposedName = action == .copy ? name + " Copy" : name
        nameError = nil
        naming = action
    }

    func cancelNaming() {
        naming = nil
        nameError = nil
        focus()
    }

    func commitName(save: Bool) {
        guard let naming else { return }
        do {
            if naming == .rename && (!save || url != nil) {
                let target: URL
                if let url {
                    target = try store.rename(url, to: proposedName)
                    self.url = target
                } else {
                    // A draft can have a name before its first write.
                    target = try store.destination(proposedName)
                }
                setTitle(target.deletingPathExtension().lastPathComponent)
                hasChosenName = true
                if !save {
                    cancelNaming()
                    return
                }
                try saveEdits()
            } else {
                try saveEdits(as: proposedName)
            }
            self.naming = nil
            // Let SwiftUI dismiss the popover before starting the return morph.
            DispatchQueue.main.async { [weak self] in self?.finishSave() }
        } catch {
            nameError = error.localizedDescription
        }
    }

    func save() {
        guard naming == nil, canSave else { return }
        guard hasChosenName else {
            beginNaming(.save)
            return
        }
        do {
            try saveEdits()
            finishSave()
        } catch {
            if url == nil {
                beginNaming(.save)
                nameError = error.localizedDescription
            } else {
                report(error)
                beginNaming(.copy)
            }
        }
    }

    private func finishSave() {
        if preferences.options.closeAfterSaving {
            if let onCloseAfterSaving { onCloseAfterSaving() } else { window?.performClose(nil) }
        } else {
            focus()
        }
    }

    func saveEdits(as newName: String? = nil) throws {
        let text = editor.string
        if let url, newName == nil {
            try store.update(text, at: url, original: original)
        } else {
            let target = try store.create(text, named: newName ?? name)
            url = target
            hasChosenName = true
            setTitle(target.deletingPathExtension().lastPathComponent)
        }
        original = text
        setEdited(false)
    }

    private func setEdited(_ edited: Bool) {
        hasUnsavedChanges = edited
        window?.isDocumentEdited = edited
    }

    private func setTitle(_ title: String) {
        name = title
        window?.title = title + ".luau"
    }

    func confirmChanges() -> Bool {
        guard hasUnsavedChanges else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(name).luau”?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: "Don’t Save")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            do {
                try saveEdits()
                return true
            } catch {
                report(error)
                beginNaming(.copy)
                return false
            }
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func didClose() {
        search.close()
        goToLine.close()
        url = nil
        hasUnsavedChanges = false
        naming = nil
        window?.isDocumentEdited = false
    }

    private func report(_ error: Error) {
        NSAlert(error: error).runModal()
    }
}
