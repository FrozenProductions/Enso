import AppKit
import Observation

/// Owns one editing session, including its text view, search panels and save decisions.
/// The main editor and welcome tour each keep their own workspace.
@MainActor
@Observable
final class ScriptWorkspace {
    enum Naming { case save, rename, copy }

    let editor = LuauTextView(frame: .zero)
    let search: EditorSearch
    let goToLine: GoToLine
    let prompts: UserPrompts
    private let library: ScriptLibrary
    private var store: ScriptLibrary
    private(set) var isBusy = false
    private(set) var editRevision = 0
    let preferences: EditorPreferences
    var notice: EditorNotice?
    weak var window: NSWindow?
    var onCloseAfterSaving: (() -> Void)?
    /// The baseline for detecting edits and checking for changes on disk. A new
    /// draft starts clean even when the tour supplies sample text.
    private var original = "" {
        didSet { originalUTF16 = Array(original.utf16) }
    }
    @ObservationIgnored private var originalUTF16: [UInt16] = []
    @ObservationIgnored private var positions = DocumentPositions()
    private var url: URL?
    private var hasChosenName = false
    private(set) var name = ScriptName.untitled
    private var hasUnsavedChanges = false
    var naming: Naming?
    var proposedName = ""
    var nameError: String?
    var canSave: Bool { hasUnsavedChanges || url == nil }

    init(store: ScriptStore? = nil, preferences: EditorPreferences? = nil, environment: AppEnvironment = .live) {
        let preferences = preferences ?? environment.editorPreferences
        self.preferences = preferences
        prompts = environment.prompts
        library = store.map(ScriptLibrary.init) ?? environment.library
        self.store = library
        search = EditorSearch(editor: editor, preferences: preferences)
        goToLine = GoToLine(editor: editor)
        editor.configure()
        editor.onEdit = { [weak self] range in
            guard let self else { return }
            editRevision += 1
            search.scheduleRefresh()
            setEdited(differsFromOriginal(in: range))
        }
    }

    func open(_ file: ScriptFile? = nil, draft: String = "", onFailure: (() -> Void)? = nil) async -> Bool {
        do {
            return try await openDocument(file, draft: draft, confirm: resolveChanges)
        } catch {
            onFailure?()
            await prompts.report(error, window)
            return false
        }
    }

    /// Switches documents after resolving unsaved edits. Opening the current file
    /// again succeeds without reloading it, preserving the live buffer.
    /// Returns `false` if confirmation fails and throws on file access errors.
    func openDocument(
        _ file: ScriptFile?, from source: ScriptStore? = nil, draft: String = "",
        confirm: () async -> Bool
    ) async throws -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        let store = source.flatMap { $0.directory == library.directory ? nil : ScriptLibrary(store: $0) } ?? library
        let destination: URL?
        if let file {
            if matches(file.url) {
                try await store.validate(file)
                return true
            }
            // Read first: an unreadable destination must never cost the current draft.
            let (item, initial) = try await store.load(file)
            var text = initial
            if hasUnsavedChanges {
                guard await confirm() else { return false }
                let revision = editRevision
                text = try await store.read(item)
                guard revision == editRevision else { return false }
            }
            destination = item.url
            original = text
            setTitle(item.name)
        } else {
            guard await confirm() else { return false }
            let revision = editRevision
            let title = try await store.availableName()
            guard revision == editRevision else { return false }
            destination = nil
            original = draft
            setTitle(title)
        }
        let position = destination.flatMap { positions.take($0) }
        rememberPosition()
        url = destination
        self.store = store
        notice = nil
        naming = nil
        hasChosenName = file != nil
        search.close()
        goToLine.close()
        editor.load(original, restoring: position)
        setEdited(false)
        focus()
        return true
    }

    private func rememberPosition() {
        guard let url else { return }
        positions.remember(editor.documentPosition, for: url)
    }

    func forgetPosition(for url: URL) {
        _ = positions.take(url)
    }

    func matches(_ item: URL) -> Bool { url?.standardizedFileURL == item.standardizedFileURL }

    func blocksTrash(of item: URL) -> Bool { matches(item) && (hasUnsavedChanges || isBusy) }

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
        guard !isBusy || action == .copy else { return }
        proposedName = action == .copy ? name + " Copy" : name
        nameError = nil
        naming = action
    }

    func cancelNaming() {
        naming = nil
        nameError = nil
        focus()
    }

    /// Applies the naming popover’s action. A rename can change a draft’s title
    /// without writing it. Setting `save` to `true` also commits the editor contents.
    func commitName(save: Bool) async {
        guard !isBusy, let naming else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if naming == .rename && (!save || url != nil) {
                let target: URL
                if let url {
                    target = try await store.rename(url, to: proposedName, original: original)
                    self.url = target
                } else {
                    // A draft can have a name before its first write.
                    target = try await store.destination(proposedName)
                }
                setTitle(target.deletingPathExtension().lastPathComponent)
                hasChosenName = true
                if !save {
                    cancelNaming()
                    return
                }
                try await saveEdits()
            } else {
                try await saveEdits(as: proposedName)
            }
            self.naming = nil
            // Let SwiftUI dismiss the popover before starting the return morph.
            DispatchQueue.main.async { [weak self] in self?.finishSave() }
        } catch {
            nameError = error.localizedDescription
        }
    }

    var canExecute: Bool { !isBusy && naming == nil && editor.isEditable }

    func execute(
        confirm: (_ name: String, _ needsName: Bool) async -> ExecutionPrompt.Choice,
        send: (String) async throws -> Void
    ) async {
        guard canExecute else { return }
        isBusy = true
        defer { isBusy = false }
        notice = nil
        let choice = canSave ? await confirm(name, url == nil) : .skipSave
        let script = editor.string
        switch choice {
        case .cancel: return
        case .skipSave: break
        case .save(let newName):
            do {
                // Save this snapshot without invoking the normal close-after-saving behavior.
                try await saveEdits(as: newName)
            } catch {
                notice = EditorNotice(.failure("Couldn’t save. " + error.localizedDescription))
                return
            }
        }
        do {
            try await send(script)
            notice = EditorNotice(.sent)
        } catch {
            notice = EditorNotice(.failure(error.localizedDescription))
        }
    }

    func requestSave() {
        guard !isBusy, naming == nil, canSave else { return }
        if hasChosenName {
            Task { await save() }
        } else {
            beginNaming(.save)
        }
    }

    func save() async {
        guard !isBusy, naming == nil, canSave else { return }
        guard hasChosenName else {
            beginNaming(.save)
            return
        }
        isBusy = true
        do {
            try await saveEdits()
            isBusy = false
            finishSave()
        } catch {
            if url == nil {
                isBusy = false
                beginNaming(.save)
                nameError = error.localizedDescription
            } else {
                await prompts.report(error, window)
                isBusy = false
                beginNaming(.copy)
            }
        }
    }

    private func finishSave() {
        guard !hasUnsavedChanges, !isBusy, url != nil else { return }
        if preferences.options.closeAfterSaving {
            if let onCloseAfterSaving { onCloseAfterSaving() } else { window?.performClose(nil) }
        } else {
            window?.makeFirstResponder(editor)
            notice = EditorNotice(.saved)
        }
    }

    /// Writes the buffer and marks it clean. Supplying a name creates a new file
    /// and makes it the destination for subsequent saves.
    func saveEdits(as newName: String? = nil) async throws {
        let text = editor.string
        let target = try await store.save(
            text, at: newName == nil ? url : nil, name: newName ?? name, original: original)
        if newName != nil { rememberPosition() }
        url = target
        hasChosenName = true
        setTitle(target.deletingPathExtension().lastPathComponent)
        original = text
        setEdited(!editor.string.utf8.elementsEqual(text.utf8))
    }

    private func differsFromOriginal(in range: NSRange?) -> Bool {
        // TextKit offsets are UTF-16. Check the storage directly before bridging the whole buffer.
        if let storage = editor.textStorage {
            guard storage.length == originalUTF16.count else { return true }
            if let range, let offsets = Range(range), offsets.upperBound <= storage.length {
                let text = storage.mutableString
                for offset in offsets where text.character(at: offset) != originalUTF16[offset] {
                    return true
                }
            }
        }
        // A matching edit can leave earlier changes elsewhere in the script.
        return !editor.string.utf8.elementsEqual(original.utf8)
    }

    private func setEdited(_ edited: Bool) {
        hasUnsavedChanges = edited
        window?.isDocumentEdited = edited
    }

    private func setTitle(_ title: String) {
        name = title
        window?.title = title + ScriptName.suffix
    }

    var canCloseImmediately: Bool { !isBusy && !hasUnsavedChanges }

    func afterConfirmation(_ action: @escaping @MainActor () -> Void) {
        guard !isBusy else { return }
        if canCloseImmediately {
            action()
        } else {
            Task { if await confirmChanges() { action() } }
        }
    }

    func confirmChanges() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        return await resolveChanges()
    }

    func resolveChanges() async -> Bool {
        guard hasUnsavedChanges else { return true }
        let revision = editRevision
        let decision = await prompts.changes(name, window)
        guard revision == editRevision else { return false }
        switch decision {
        case .save:
            do {
                try await saveEdits()
                return !hasUnsavedChanges
            } catch {
                await prompts.report(error, window)
                beginNaming(.copy)
                return false
            }
        case .discard: return true
        case .cancel: return false
        }
    }

    func didClose() {
        rememberPosition()
        search.close()
        goToLine.close()
        url = nil
        hasUnsavedChanges = false
        naming = nil
        window?.isDocumentEdited = false
    }
}
