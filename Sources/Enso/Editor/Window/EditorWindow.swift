import Luminare
import SwiftUI

/// Reuses one editor window. Opening from the wheel schedules a return to
/// Scripts when the window closes, even if the user switches documents first.
@MainActor
final class EditorWindow: NSObject, NSWindowDelegate {
    private let wheel: WheelPanel
    let window: ScriptWindow
    let workspace: ScriptWorkspace
    private let backdrop = NSHostingView(rootView: EnsoGlass(shape: RoundedRectangle(cornerRadius: 16)))

    init(wheel: WheelPanel) {
        workspace = ScriptWorkspace(environment: wheel.environment)
        self.wheel = wheel
        let size = WindowMetrics.editorSize
        window = ScriptWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        window.delegate = self
        window.preferences = wheel.environment.preferences
        window.sendScript = wheel.environment.executor.execute
        window.workspace = workspace
        window.animationBehavior = .none
        window.title = ScriptName.untitled + ScriptName.suffix
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = NSColor.white.withAlphaComponent(0.001)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentMinSize = WindowMetrics.editorMinimum

        workspace.window = window
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        // Keep the live material out of the bitmap used by EditorMorph.
        backdrop.safeAreaRegions = []
        backdrop.sizingOptions = []
        backdrop.frame = container.bounds
        backdrop.autoresizingMask = [.width, .height]
        backdrop.isHidden = true
        container.addSubview(backdrop)
        let card = NSHostingView(rootView: EditorCard(workspace: workspace)
            .environmentObject(wheel.environment.preferences))
        card.safeAreaRegions = []
        card.sizingOptions = []
        card.frame = container.bounds
        card.autoresizingMask = [.width, .height]
        container.addSubview(card)
        window.contentView = container
        window.titleBarButtonConfiguration = .init(
            padding: EditorCard.inset + EditorCard.headerHeight / 2 - 7, spacing: 0)
        window.initialFirstResponder = workspace.editor
        window.layoutIfNeeded()
        window.center()
    }

    /// Opens a chosen file in its own directory so saves and copies stay beside it.
    /// With no URL, starts a new draft in the library.
    func presentFromMenu(_ url: URL? = nil) async {
        guard workspace.naming == nil else { return }
        do {
            let file = url.map { ScriptFile(url: $0, modified: .distantPast) }
            let source = url.map {
                ScriptStore(directory: $0.deletingLastPathComponent(), orderDefaults: wheel.environment.defaults)
            }
            guard try await workspace.openDocument(file, from: source, confirm: workspace.resolveChanges) else {
                if workspace.naming != nil { focusEditor() }
                return
            }
            focusEditor()
        } catch {
            await workspace.prompts.report(error, window)
        }
    }

    func present(_ file: ScriptFile? = nil, onFailure: (() -> Void)? = nil) async {
        let target = wheel.scriptReturn
        guard await workspace.open(file, onFailure: onFailure) else {
            if workspace.naming != nil { focusEditor() }
            return
        }
        wheel.presentation.state.editorTarget = target
        if window.isVisible || window.isMiniaturized {
            focusEditor()
            return
        }
        wheel.presentation.transition(self, wheel: wheel)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard !wheel.isMorphing else { return false }
        guard workspace.canCloseImmediately else {
            workspace.afterConfirmation { [self] in
                prepareToClose()
                sender.close()
            }
            return false
        }
        prepareToClose()
        return true
    }

    private func prepareToClose() {
        workspace.didClose()
        if let target = wheel.presentation.state.takeEditorTarget() {
            wheel.presentation.transition(self, wheel: wheel, returning: target)
        }
    }

    func hideBackdrop() { backdrop.isHidden = true }

    func activateEditor() {
        window.prepareForPresentation()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
    }

    func closeAfterTrash(_ url: URL) {
        defer { workspace.forgetPosition(for: url) }
        guard workspace.matches(url), workspace.canCloseImmediately else { return }
        workspace.didClose()
        wheel.presentation.state.editorTarget = nil
        window.close()
    }

    func focusEditor() {
        backdrop.isHidden = false
        window.alphaValue = 1
        activateEditor()
        wheel.presentation.focusEditor(from: wheel)
        workspace.focus()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if workspace.naming == nil { workspace.focus() }
    }
}
