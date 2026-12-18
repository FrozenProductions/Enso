import Luminare
import SwiftUI

final class ScriptWindow: EnsoWindow {
    var nameButton = CGRect.zero
    weak var workspace: ScriptWorkspace?

    // Enso has no Edit menu. AppKit can offer key equivalents to unfocused subviews.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handlePanelShortcut(event) { return true }
        guard let text = firstResponder as? NSTextView else { return super.performKeyEquivalent(with: event) }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if let editor = text as? LuauTextView, editor.handleLineCommand(event) { return true }
        if modifiers == [.command, .shift], key == "z" {
            text.undoManager?.redo()
            return true
        }
        guard modifiers == .command else { return super.performKeyEquivalent(with: event) }
        switch key {
        case "a": text.selectAll(nil)
        case "c": text.copy(nil)
        case "x": text.cut(nil)
        case "v": text.pasteAsPlainText(nil)
        case "z": text.undoManager?.undo()
        case "s": workspace?.save()
        case "w": performClose(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    private func handlePanelShortcut(_ event: NSEvent) -> Bool {
        guard let workspace, workspace.naming == nil else { return false }
        let search = workspace.search
        let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let key = event.charactersIgnoringModifiers?.lowercased()
        let goToLine = workspace.goToLine
        if modifiers == .command, key == "p" {
            search.close()
            if goToLine.isVisible { goToLine.close() } else { goToLine.show() }
        } else if goToLine.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            goToLine.close()
        } else if modifiers == .command, key == "f" {
            goToLine.close()
            if search.isVisible { search.close() } else { search.show() }
        } else if search.isVisible, modifiers.isEmpty, event.keyCode == 53 {
            search.close()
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

    func present(_ file: ScriptFile? = nil, onFailure: ((Error) -> Void)? = nil) {
        guard workspace.open(file, onFailure: onFailure) else {
            if workspace.naming != nil { focusEditor() }
            return
        }
        if window.isVisible || window.isMiniaturized {
            focusEditor()
            return
        }
        transition(opening: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard !wheel.isMorphing, workspace.confirmChanges() else { return false }
        workspace.didClose()
        transition(opening: false)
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

private struct EditorCard: View {
    static let inset: CGFloat = 10
    static let headerHeight: CGFloat = 32
    let workspace: ScriptWorkspace
    @ObservedObject private var preferences = EditorPreferences.shared
    @State private var notchFrame = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    ZStack {
                        if workspace.goToLine.isVisible {
                            GoToLineBar(destination: workspace.goToLine)
                                .transition(.notchDrop(width: notchFrame.width))
                        }
                    }
                    .animation(reduceMotion || Preferences.shared.duration == 0 ? nil : .easeInOut(duration: 0.38),
                               value: workspace.goToLine.isVisible)
                }
                .overlay(alignment: .topTrailing) {
                    if workspace.search.isVisible {
                        EditorSearchBar(search: workspace.search)
                            .padding(.top, 8)
                            .padding(.trailing, 16)
                    }
                }
        }
        .luminareTint(overridingWith: .blue)
        .tint(.blue)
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
        editor.apply(options)
        if scroll.rulersVisible != options.showLineNumbers { scroll.rulersVisible = options.showLineNumbers }
        (scroll.verticalRulerView as? LineNumberRuler)?.apply(options)
    }
}
