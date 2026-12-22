import AppKit

/// Routes menu commands and global shortcuts between the tour, wheel and
/// regular windows. The app keeps listening after the last window closes.
@MainActor
final class EnsoDelegate: NSObject, NSApplicationDelegate {
    private let environment: AppEnvironment
    private var activation = ShortcutActivation()
    private lazy var windows = WindowCoordinator(environment: environment) { [weak self] in self?.select($0) }
    private var panel: WheelPanel { windows.panel }
    private var shortcuts: ShortcutStore { environment.shortcuts }

    init(environment: AppEnvironment = .live) {
        self.environment = environment
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = environment.preferences.theme.appearance
        NSApp.setActivationPolicy(.accessory)
        environment.updater.start()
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

        var needsWelcome = WelcomeWindow.needsWelcome(in: environment.defaults)
        #if DEBUG
        if CommandLine.arguments.contains("--force-onboarding") { needsWelcome = true }
        #endif
        startShortcuts(needsWelcome: needsWelcome, shouldRetry: environment.prompts.retryShortcut)
        if needsWelcome {
            showWelcome(nil)
            return
        }
        if !environment.preferences.startHidden, !panel.isVisible { windows.showWheel() }
    }

    func startShortcuts(needsWelcome: Bool, shouldRetry: (Shortcut) -> Bool) {
        shortcuts.start { [weak self] pressed in self?.handleShortcut(pressed: pressed) }
        // The welcome recorder shows key conflicts inline, but cannot repair a missing handler.
        guard !shortcuts.hasHandler || (!needsWelcome && shortcuts.message != nil) else { return }
        if shouldRetry(shortcuts.current) { shortcuts.apply(shortcuts.current) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if EnsoWindow.hasOpenWindows { return true }
        windows.showWheel()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep listening for the wheel shortcut when no windows are open.
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        windows.requestQuit { sender.reply(toApplicationShouldTerminate: $0) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment.editorPreferences.flush()
        shortcuts.shutdown()
    }

    @objc func showSettings(_ sender: Any?) { windows.showSettings(fromWheel: false) }
    @objc func newScript(_ sender: Any?) { Task { await windows.openFromMenu(chooseFile: false) } }
    @objc func openScript(_ sender: Any?) { Task { await windows.openFromMenu(chooseFile: true) } }
    @objc func showWelcome(_ sender: Any?) { windows.showWelcome() }

    @objc func showGuide(_ sender: Any?) {
        guard let url = URL(string: "https://github.com/FrozenProductions/Enso#readme") else { return }
        NSWorkspace.shared.open(url)
    }

    private func select(_ option: WheelOption) {
        switch option {
        case .settings:
            windows.showSettings(fromWheel: true)
        case .roblox:
            panel.dismiss()
            Task { await openRoblox() }
        case .quit:
            NSApp.terminate(nil)
        case .viewScripts:
            panel.showScripts()
        case .createScript:
            windows.openFromWheel(nil)
        case .scriptAction(let action, let file):
            perform(action, on: file)
        case .scripts, .file, .back, .previous, .next:
            break
        }
    }

    private func perform(_ action: ScriptAction, on file: ScriptFile) {
        switch action {
        case .open:
            windows.openFromWheel(file)
        case .execute:
            panel.performScriptAction { [self] in
                do {
                    let script = try await environment.library.read(file)
                    try await environment.executor.execute(script)
                    panel.dismiss()
                } catch {
                    panel.refreshScripts(after: file)
                    environment.prompts.failure("Couldn’t send " + file.url.lastPathComponent, error.localizedDescription)
                }
            }
        case .trash:
            panel.performScriptAction { [self] in await windows.trash(file) }
        }
    }

    private func openRoblox() async {
        let workspace = NSWorkspace.shared
        let title = "Couldn’t open Roblox"
        guard let url = workspace.urlForApplication(withBundleIdentifier: "com.roblox.RobloxPlayer") else {
            environment.prompts.failure(title, "Install the Roblox app and try again.")
            return
        }
        do {
            try await workspace.openApplication(at: url, configuration: .init())
        } catch {
            environment.prompts.failure(title, error.localizedDescription)
        }
    }

    private func handleShortcut(pressed: Bool) {
        let blocked = windows.confirmingQuit || panel.blocksShortcut || NSApp.modalWindow != nil
        switch activation.handle(pressed: pressed, recording: shortcuts.recording, blocked: blocked) {
        case .toggle:
            if let welcome = windows.welcome, welcome.window.isKeyWindow {
                welcome.tour.handleShortcut()
            } else if panel.isOpen {
                panel.dismiss()
            } else {
                windows.showWheel()
            }
        case .stopRecording:
            shortcuts.stopRecording()
        case .none:
            break
        }
    }
}
