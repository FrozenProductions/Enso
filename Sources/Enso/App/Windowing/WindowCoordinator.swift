import AppKit

/// Owns the regular windows and routes their handoffs to one nonactivating wheel.
@MainActor
final class WindowCoordinator {
    private let environment: AppEnvironment
    private let select: (WheelOption) -> Void
    private(set) lazy var panel = WheelPanel(environment: environment)
    private lazy var settings = SettingsWindow(environment: environment)
    private(set) var welcome: WelcomeWindow?
    private var editorWindow: EditorWindow?
    private var choosingFile = false
    private(set) var confirmingQuit = false

    init(environment: AppEnvironment, select: @escaping (WheelOption) -> Void) {
        self.environment = environment
        self.select = select
    }

    var editor: EditorWindow {
        if let editorWindow { return editorWindow }
        let controller = EditorWindow(wheel: panel)
        editorWindow = controller
        return controller
    }

    func showWheel() {
        guard !confirmingQuit, !choosingFile, !panel.blocksShortcut else { return }
        panel.present(onSelect: select)
    }

    func showSettings(fromWheel: Bool) {
        guard !confirmingQuit else { return }
        panel.presentation.cancelReturn()
        guard fromWheel else { return settings.present() }
        settings.present { [weak self] window in
            guard let self, environment.preferences.returnAfterSettings else { return }
            returnToWheel(after: window)
        }
        panel.dismiss()
    }

    func showWelcome() {
        guard !confirmingQuit else { return }
        panel.presentation.cancelReturn()
        if panel.isOpen { panel.dismiss() }
        if welcome == nil {
            welcome = WelcomeWindow(environment: environment) { [weak self] exit in
                guard let self, let window = welcome?.window else { return }
                welcome = nil
                if exit == .wheel { returnToWheel(after: window) }
            }
        }
        welcome?.present()
    }

    private func returnToWheel(after window: NSWindow) {
        guard !confirmingQuit else { return }
        panel.presentation.returnAfterClosing(window, to: panel, onSelect: select)
    }

    func openFromMenu(chooseFile: Bool) async {
        guard !confirmingQuit, !choosingFile, !panel.isMorphing else { return }
        panel.presentation.cancelReturn()
        if chooseFile {
            choosingFile = true
            defer { choosingFile = false }
            guard let url = await environment.prompts.chooseScript(environment.library.directory),
                  !confirmingQuit, !panel.isMorphing else { return }
            await editor.presentFromMenu(url)
        } else {
            await editor.presentFromMenu()
        }
    }

    func openFromWheel(_ file: ScriptFile?) {
        guard !confirmingQuit else { return }
        panel.performScriptAction { [self] in
            await editor.present(file) { [panel] in
                if let file { panel.refreshScripts(after: file) }
            }
        }
    }

    func trash(_ file: ScriptFile) async {
        let prompts = environment.prompts
        guard !returnToDirtyEditor(for: file), prompts.confirmTrash(file),
              !returnToDirtyEditor(for: file) else { return }
        let workspace = editorWindow?.workspace
        let editor = workspace?.matches(file.url) == true ? workspace?.editor : nil
        let wasEditable = editor?.isEditable
        editor?.isEditable = false
        defer { if let wasEditable { editor?.isEditable = wasEditable } }
        do {
            try await environment.library.trash(file)
            editorWindow?.closeAfterTrash(file.url)
            panel.didTrash(file)
        } catch {
            panel.refreshScripts(after: file)
            await prompts.report(error, nil)
        }
    }

    private func returnToDirtyEditor(for file: ScriptFile) -> Bool {
        guard let editorWindow, editorWindow.workspace.blocksTrash(of: file.url) else { return false }
        if environment.prompts.offerEditor(file) { editorWindow.focusEditor() }
        return true
    }

    func requestQuit(reply: @escaping (Bool) -> Void) -> NSApplication.TerminateReply {
        guard !confirmingQuit else { return .terminateLater }
        panel.presentation.cancelReturn()
        panel.orderOut(nil)
        let workspaces = [welcome?.tour.workspace, editorWindow?.workspace].compactMap { $0 }
        if workspaces.allSatisfy(\.canCloseImmediately) { return .terminateNow }
        confirmingQuit = true
        Task {
            let approved = await Self.confirmQuit(workspaces)
            confirmingQuit = false
            reply(approved)
        }
        return .terminateLater
    }

    static func confirmQuit(_ workspaces: [ScriptWorkspace]) async -> Bool {
        let revisions = workspaces.map(\.editRevision)
        for workspace in workspaces {
            guard await workspace.confirmChanges() else { return false }
        }
        // While a sheet is up another window can still receive edits.
        return zip(workspaces, revisions).allSatisfy { !$0.isBusy && $0.editRevision == $1 }
    }
}
