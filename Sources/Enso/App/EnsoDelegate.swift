import AppKit
import UniformTypeIdentifiers

/// Routes menu commands and global shortcuts between the tour, wheel and
/// regular windows. The app keeps listening after the last window closes.
@MainActor
final class EnsoDelegate: NSObject, NSApplicationDelegate {
    private lazy var panel = WheelPanel()
    private var editorWindow: EditorWindow?
    private lazy var settingsWindow = SettingsWindow()
    private var welcome: WelcomeWindow?
    private var activation = ShortcutActivation()

    private let shortcuts: ShortcutStore

    init(shortcuts: ShortcutStore = .shared) {
        self.shortcuts = shortcuts
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LegacyPreferences.migrate()
        NSApp.appearance = Preferences.shared.theme.appearance
        NSApp.setActivationPolicy(.accessory)
        AppUpdater.shared.start()
        Task { await finishLaunch() }
    }

    private func finishLaunch() async {
        if CommandLine.arguments.contains("--replace-running"),
            let identifier = Bundle.main.bundleIdentifier
        {
            let previous = [identifier, LegacyPreferences.bundleID]
                .flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            for app in previous { app.terminate() }
            for _ in 0..<40 {
                if previous.allSatisfy(\.isTerminated) { break }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }

        var needsWelcome = WelcomeWindow.needsWelcome()
        #if DEBUG
        if CommandLine.arguments.contains("--force-onboarding") { needsWelcome = true }
        #endif
        startShortcuts(needsWelcome: needsWelcome) { shortcut in
            let alert = NSAlert()
            alert.messageText = "Enso couldn’t register " + shortcut.label
            alert.informativeText = "Quit any older copy of Enso and retry, or choose another shortcut in Settings."
            alert.addButton(withTitle: "Retry")
            alert.addButton(withTitle: "Continue")
            return alert.runModal() == .alertFirstButtonReturn
        }
        if needsWelcome {
            showWelcome(nil)
            return
        }
        if !Preferences.shared.startHidden, !panel.isVisible { show() }
    }

    func startShortcuts(needsWelcome: Bool, shouldRetry: (Shortcut) -> Bool) {
        shortcuts.start { [weak self] pressed in self?.handleShortcut(pressed: pressed) }
        // The welcome recorder shows key conflicts inline, but cannot repair a missing handler.
        guard !shortcuts.hasHandler || (!needsWelcome && shortcuts.message != nil) else { return }
        if shouldRetry(shortcuts.current) { shortcuts.apply(shortcuts.current) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if EnsoWindow.hasOpenWindows { return true }
        show()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep listening for the wheel shortcut when no windows are open.
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        panel.orderOut(nil)
        let workspaces = [welcome?.tour.workspace, editorWindow?.workspace].compactMap { $0 }
        if workspaces.allSatisfy(\.canCloseImmediately) { return .terminateNow }
        Task {
            for workspace in workspaces {
                guard await workspace.confirmChanges() else {
                    sender.reply(toApplicationShouldTerminate: false)
                    return
                }
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        EditorPreferences.shared.flush()
        shortcuts.shutdown()
    }

    private func show() {
        guard !panel.isMorphing, !panel.isPinned else { return }
        panel.present { [weak self] option in self?.select(option) }
    }

    @objc func showSettings(_ sender: Any?) {
        settingsWindow.present()
    }

    @objc func newScript(_ sender: Any?) {
        guard !panel.isMorphing else { return }
        Task { await editor.presentFromMenu() }
    }

    @objc func openScript(_ sender: Any?) {
        guard !panel.isMorphing else { return }
        let picker = NSOpenPanel()
        picker.directoryURL = ScriptLibrary.shared.directory
        picker.allowedContentTypes = [UTType(filenameExtension: "luau") ?? .plainText]
        picker.canChooseDirectories = false
        picker.resolvesAliases = true
        guard picker.runModal() == .OK, let url = picker.url else { return }
        Task { await editor.presentFromMenu(url) }
    }

    @objc func showWelcome(_ sender: Any?) {
        if panel.isOpen { panel.dismiss() }
        if welcome == nil {
            welcome = WelcomeWindow { [weak self] exit in
                guard let self, let window = welcome?.window else { return }
                welcome = nil
                if exit == .wheel {
                    panel.returnAfterClosing(window) { [weak self] option in self?.select(option) }
                }
            }
        }
        welcome?.present()
    }

    @objc func showGuide(_ sender: Any?) {
        guard let url = URL(string: "https://github.com/FrozenProductions/Enso#readme") else { return }
        NSWorkspace.shared.open(url)
    }

    private func settings() {
        // Transfer focus directly from the wheel before it can return to the underlying app.
        settingsWindow.present(from: panel)
    }

    private func select(_ option: WheelOption) {
        switch option {
        case .settings:
            settings()
        case .roblox:
            panel.dismiss()
            Task { await openRoblox() }
        case .quit:
            NSApp.terminate(nil)
        case .viewScripts:
            panel.showScripts()
        case .createScript:
            showEditor()
        case .scriptAction(let action, let file):
            perform(action, on: file)
        case .scripts, .file, .back, .previous, .next:
            break
        }
    }

    private var editor: EditorWindow {
        if let editorWindow { return editorWindow }
        let controller = EditorWindow(wheel: panel)
        editorWindow = controller
        return controller
    }

    private func showEditor(_ file: ScriptFile? = nil) {
        panel.performScriptAction { [self] in
            await editor.present(file) { [panel] error in
                if let file { panel.refreshScripts(after: file) }
                NSAlert(error: error).runModal()
            }
        }
    }

    private func perform(_ action: ScriptAction, on file: ScriptFile) {
        switch action {
        case .open:
            showEditor(file)
        case .execute:
            panel.performScriptAction { [self] in
                do {
                    let script = try await ScriptLibrary.shared.read(file)
                    try await Executor.shared.execute(script)
                    panel.dismiss()
                } catch {
                    panel.refreshScripts(after: file)
                    let alert = NSAlert()
                    alert.messageText = "Couldn’t send " + file.url.lastPathComponent
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        case .trash:
            guard !returnToDirtyEditor(for: file), ScriptDialogs.confirmTrash(file),
                  !returnToDirtyEditor(for: file) else { return }
            panel.performScriptAction { [self] in
                let workspace = editorWindow?.workspace
                let editing = workspace?.matches(file.url) == true
                guard !returnToDirtyEditor(for: file) else { return }
                if editing { workspace?.editor.isEditable = false }
                defer { if editing { workspace?.editor.isEditable = true } }
                do {
                    try await ScriptLibrary.shared.trash(file)
                    editorWindow?.closeAfterTrash(file.url)
                    panel.didTrash(file)
                } catch {
                    panel.refreshScripts(after: file)
                    NSAlert(error: error).runModal()
                }
            }
        }
    }

    private func returnToDirtyEditor(for file: ScriptFile) -> Bool {
        guard let editorWindow, editorWindow.workspace.blocksTrash(of: file.url) else { return false }
        if ScriptDialogs.offerEditor(file) { editorWindow.focusEditor() }
        return true
    }

    private func openRoblox() async {
        let workspace = NSWorkspace.shared
        let alert = NSAlert()
        alert.messageText = "Couldn’t open Roblox"
        guard let url = workspace.urlForApplication(withBundleIdentifier: "com.roblox.RobloxPlayer") else {
            alert.informativeText = "Install the Roblox app and try again."
            alert.runModal()
            return
        }
        do {
            try await workspace.openApplication(at: url, configuration: .init())
        } catch {
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func handleShortcut(pressed: Bool) {
        let blocked = panel.blocksShortcut || NSApp.modalWindow != nil
        switch activation.handle(pressed: pressed, recording: shortcuts.recording, blocked: blocked) {
        case .toggle:
            if let welcome, welcome.window.isKeyWindow {
                welcome.tour.handleShortcut()
            } else if panel.isOpen {
                panel.dismiss()
            } else {
                show()
            }
        case .stopRecording:
            shortcuts.stopRecording()
        case .none:
            break
        }
    }
}
