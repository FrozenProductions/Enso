import Luminare
import SwiftUI

final class ScriptWindow: EnsoWindow {
    var nameButton = CGRect.zero
    var hostsWelcome = false
    weak var workspace: ScriptWorkspace?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let editor = firstResponder as? LuauTextView, editor.handleLineCommand(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(saveScript(_:)):
            return workspace?.canSave == true && workspace?.naming == nil
        case #selector(findNext(_:)), #selector(findPrevious(_:)):
            return workspace?.search.canNavigate == true && workspace?.naming == nil
        case #selector(saveCopy(_:)), #selector(toggleFind(_:)), #selector(toggleReplace(_:)), #selector(toggleGoToLine(_:)):
            return workspace != nil && workspace?.naming == nil
        case #selector(toggleLineNumbers(_:)):
            item.state = EditorPreferences.shared.options.showLineNumbers ? .on : .off
            return true
        case #selector(toggleWrapping(_:)):
            item.state = EditorPreferences.shared.options.wrapLongLines ? .on : .off
            return true
        default:
            return super.validateMenuItem(item)
        }
    }

    @objc func saveScript(_ sender: Any?) { workspace?.save() }
    @objc func saveCopy(_ sender: Any?) { workspace?.beginNaming(.copy) }
    @objc func toggleLineNumbers(_ sender: Any?) { EditorPreferences.shared.options.showLineNumbers.toggle() }
    @objc func toggleWrapping(_ sender: Any?) { EditorPreferences.shared.options.wrapLongLines.toggle() }

    @objc func toggleFind(_ sender: Any?) {
        guard let workspace else { return }
        workspace.goToLine.close()
        if workspace.search.isVisible { workspace.search.close() } else { workspace.search.show() }
    }

    @objc func toggleReplace(_ sender: Any?) {
        workspace?.goToLine.close()
        workspace?.search.toggleReplace()
    }

    @objc func toggleGoToLine(_ sender: Any?) {
        guard let workspace else { return }
        workspace.search.close()
        if workspace.goToLine.isVisible { workspace.goToLine.close() } else { workspace.goToLine.show() }
    }

    @objc func findNext(_ sender: Any?) { workspace?.search.move() }
    @objc func findPrevious(_ sender: Any?) { workspace?.search.move(backward: true) }

    private func handlePanelShortcut(_ event: NSEvent) -> Bool {
        guard let workspace, workspace.naming == nil else { return false }
        let search = workspace.search
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let goToLine = workspace.goToLine
        if modifiers == .command, key == "p" {
            toggleGoToLine(nil)
        } else if goToLine.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            goToLine.close()
        } else if modifiers == [.command, .option], key == "f" {
            toggleReplace(nil)
        } else if modifiers == .command, key == "f" {
            toggleFind(nil)
        } else if search.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            search.close()
        } else if search.isVisible, modifiers == .shift, event.keyCode == 36,
            let field = firstResponder as? NSTextView, field.isFieldEditor, !field.hasMarkedText()
        {
            search.move(backward: true)
        } else if search.isVisible, key == "g", modifiers == .command || modifiers == [.command, .shift] {
            search.move(backward: modifiers.contains(.shift))
        } else {
            return false
        }
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            if handlePanelShortcut(event) { return }
            // Option-arrow events can bypass key equivalents and go straight to the responder.
            if let editor = firstResponder as? LuauTextView, editor.handleLineCommand(event) { return }
        }
        if event.type == .leftMouseDown, isHeaderBackground(event.locationInWindow) {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }

    private func isHeaderBackground(_ location: CGPoint) -> Bool {
        if hostsWelcome { return isHeaderDragLocation(location) }
        guard let contentView else { return false }
        let point = CGPoint(
            x: location.x - EditorCard.inset, y: contentView.bounds.height - location.y - EditorCard.inset)
        guard point.y >= 0, point.y < EditorCard.headerHeight,
            !nameButton.contains(point)
        else { return false }
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            if let button = standardWindowButton(kind), button.bounds.contains(button.convert(location, from: nil)) {
                return false
            }
        }
        return true
    }
}

@MainActor
final class EditorWindow: NSObject, NSWindowDelegate {
    private let wheel: WheelPanel
    private let window: ScriptWindow
    private var returnsToWheel = false
    let workspace: ScriptWorkspace
    private let backdrop = NSHostingView(rootView: EnsoGlass(shape: RoundedRectangle(cornerRadius: 16)))

    init(wheel: WheelPanel, store: ScriptStore = ScriptStore()) {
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

    func canQuit() -> Bool { workspace.confirmChanges() }

    func presentFromMenu(_ url: URL? = nil) {
        guard workspace.naming == nil else { return }
        do {
            let file = url.map { ScriptFile(url: $0, modified: .distantPast) }
            let source = url.map { ScriptStore(directory: $0.deletingLastPathComponent()) }
            guard try workspace.openDocument(file, from: source, confirm: workspace.confirmChanges) else {
                if workspace.naming != nil { focusEditor() }
                return
            }
            focusEditor()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func present(_ file: ScriptFile? = nil, onFailure: ((Error) -> Void)? = nil) {
        guard workspace.open(file, onFailure: onFailure) else {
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
        guard !wheel.isMorphing, workspace.confirmChanges() else { return false }
        workspace.didClose()
        if returnsToWheel { transition(opening: false) }
        returnsToWheel = false
        return true
    }

    private func transition(opening: Bool) {
        let duration = WheelEntrance(
            milliseconds: Preferences.shared.duration,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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

struct EditorCard: View {
    static let inset: CGFloat = 10
    static let headerHeight: CGFloat = 32
    let workspace: ScriptWorkspace
    @ObservedObject private var general = Preferences.shared
    @ObservedObject private var preferences = EditorPreferences.shared
    @State private var notchFrame = CGRect.zero

    private var cardShape: AnyShape {
        if #available(macOS 26, *) {
            AnyShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(6))))
        } else {
            AnyShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    var body: some View {
        let shape = cardShape.subtracting(NotchShape(frame: notchFrame))
        VStack(spacing: 0) {
            ScriptNotch(workspace: workspace) { frame in
                notchFrame = frame
                (workspace.window as? ScriptWindow)?.nameButton = frame
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.headerHeight)
            .coordinateSpace(name: "scriptHeader")
            EditorScrollView(editor: workspace.editor, options: preferences.options)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .overlay(alignment: .top) {
                    EditorPanel(workspace: workspace, notchWidth: notchFrame.width)
                }
        }
        .luminareTint(overridingWith: general.accent.color)
        .clipShape(cardShape)
        .background {
            shape.fill(Color(nsColor: .textBackgroundColor))
                .shadow(color: .black.opacity(0.16), radius: 4, y: 1)
        }
        .padding(Self.inset)
        .ignoresSafeArea()
    }
}

struct EditorScrollView: NSViewRepresentable {
    let editor: LuauTextView
    let options: EditorOptions
    @Environment(\.luminareTintColor) private var accent

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.clipsToBounds = true
        scroll.contentView.clipsToBounds = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        editor.frame = scroll.contentView.bounds
        scroll.documentView = editor
        let ruler = LineNumberRuler(scrollView: scroll, orientation: .verticalRuler)
        ruler.clipsToBounds = true
        ruler.configure(for: editor)
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.hasHorizontalRuler = false
        scroll.rulersVisible = options.showLineNumbers
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let color = NSColor(accent)
        if editor.insertionPointColor != color {
            editor.insertionPointColor = color
            editor.search?.updateAccent()
        }
        editor.apply(options)
        if scroll.rulersVisible != options.showLineNumbers { scroll.rulersVisible = options.showLineNumbers }
        (scroll.verticalRulerView as? LineNumberRuler)?.apply(options)
    }
}
