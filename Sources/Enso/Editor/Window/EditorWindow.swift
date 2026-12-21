import Luminare
import SwiftUI

/// Reuses one editor window. Opening from the wheel schedules a return to
/// Scripts when the window closes, even if the user switches documents first.
@MainActor
final class EditorWindow: NSObject, NSWindowDelegate {
    private let wheel: WheelPanel
    private let window: ScriptWindow
    private var returnsToWheel = false
    let workspace: ScriptWorkspace
    private let backdrop = NSHostingView(rootView: EnsoGlass(shape: RoundedRectangle(cornerRadius: 16)))

    init(wheel: WheelPanel, store: ScriptStore? = nil) {
        workspace = ScriptWorkspace(store: store)
        self.wheel = wheel
        let size = NSSize(width: 840, height: 560)
        window = ScriptWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        window.delegate = self
        window.workspace = workspace
        window.animationBehavior = .none
        window.title = "Untitled.luau"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = NSColor.white.withAlphaComponent(0.001)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentMinSize = NSSize(width: 460, height: 300)

        workspace.window = window
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        // Keep the live material out of the bitmap used by EditorMorph.
        backdrop.safeAreaRegions = []
        backdrop.sizingOptions = []
        backdrop.frame = container.bounds
        backdrop.autoresizingMask = [.width, .height]
        backdrop.isHidden = true
        container.addSubview(backdrop)
        let card = NSHostingView(rootView: EditorCard(workspace: workspace))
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
            let source = url.map { ScriptStore(directory: $0.deletingLastPathComponent()) }
            guard try await workspace.openDocument(file, from: source, confirm: workspace.resolveChanges) else {
                if workspace.naming != nil { focusEditor() }
                return
            }
            focusEditor()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func present(_ file: ScriptFile? = nil, onFailure: ((Error) -> Void)? = nil) async {
        guard await workspace.open(file, onFailure: onFailure) else {
            if workspace.naming != nil { focusEditor() }
            return
        }
        returnsToWheel = true
        if window.isVisible || window.isMiniaturized {
            focusEditor()
            return
        }
        transition(opening: true)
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
        if returnsToWheel { transition(opening: false) }
        returnsToWheel = false
    }

    private func transition(opening: Bool) {
        let duration = WheelEntrance(
            milliseconds: Preferences.shared.duration,
            reduceMotion: Preferences.shared.disableAnimations || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        ).duration
        let animated = duration > 0 && !window.isMiniaturized && (!opening || !window.isVisible)
        wheel.isMorphing = true
        if opening && animated {
            // Request activation in the original click event. Keep the real window
            // behind the morph until its final frame.
            window.alphaValue = 0
            activateEditor()
        } else if !opening {
            wheel.restoreScripts()
        }
        guard animated else {
            if opening {
                wheel.isMorphing = false
                focusEditor()
            } else {
                DispatchQueue.main.async { [wheel] in wheel.finishReturn() }
            }
            return
        }
        backdrop.isHidden = true
        let morph = EditorMorph(wheel: wheel, editor: window, opening: opening, duration: duration)
        morph.run { [self] in
            if opening {
                focusEditor()
                wheel.alphaValue = 1
                wheel.isMorphing = false
            } else {
                wheel.finishReturn()
            }
        }
    }

    private func activateEditor() {
        window.prepareForPresentation()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeMain()
    }

    func closeAfterTrash(_ url: URL) {
        guard workspace.matches(url) else { return }
        workspace.didClose()
        returnsToWheel = false
        window.close()
    }

    func focusEditor() {
        backdrop.isHidden = false
        window.alphaValue = 1
        activateEditor()
        if wheel.isMorphing {
            wheel.orderOut(nil)
        } else {
            wheel.dismiss()
        }
        workspace.focus()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if workspace.naming == nil { workspace.focus() }
    }
}
