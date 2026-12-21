import SwiftUI

/// Hosts the wheel without activating Enso. Routes AppKit input to the same
/// navigation state that SwiftUI uses to draw the ring.
final class WheelPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    private static let margin: CGFloat = 80

    var ringFrame: CGRect { frame.insetBy(dx: Self.margin / 2, dy: Self.margin / 2) }
    var isMorphing = false

    var isOpen: Bool { isVisible && !isDismissing }
    private var isDismissing = false
    private var pendingReturn: Task<Void, Never>?
    private var motion: WheelEntrance {
        WheelEntrance(
            milliseconds: Preferences.shared.duration,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private var navigation = WheelNavigation()
    private var entranceLink: CADisplayLink?
    private var onSelect: ((WheelOption) -> Void)?
    private var handlingSelection = false
    private var actionPending = false
    var isPinned: Bool { handlingSelection || actionPending }
    private let library: ScriptLibrary
    private var refresh: Task<Void, Never>?
    private var isClicking = false
    var blocksShortcut: Bool { isMorphing || isPinned || isClicking }
    private var pageTurn: Task<Void, Never>?
    private var pressedOption: WheelOption?

    init(library: ScriptLibrary = .shared) {
        self.library = library
        let side = WheelGeometry.diameter + Self.margin
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // WindowServer can pass clicks through fully transparent pixels before
        // sendEvent runs. Keep a faint backing even while the glass is animating.
        backgroundColor = NSColor.black.withAlphaComponent(0.01)
        isOpaque = false
        hasShadow = false
        animationBehavior = .none
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    func performScriptAction(_ action: @escaping @MainActor () async -> Void) {
        guard !actionPending else { return }
        actionPending = true
        Task {
            defer { actionPending = false }
            await action()
        }
    }

    func showScripts(page: Int = 0, selected: ScriptFile? = nil, returning: Bool = false) {
        navigation.showScripts(library.files, page: page, selected: selected)
        if !returning || !library.hasLoaded { reloadScripts(force: false) }
    }

    func didTrash(_ file: ScriptFile) {
        navigation.refresh(library.files, replacing: file, with: nil)
    }

    func refreshScripts(after file: ScriptFile) {
        guard case .scriptActions(file, _) = navigation.screen else { return }
        reloadScripts(force: true)
    }

    private func reloadScripts(force: Bool, startingAtLibrary: Bool = false) {
        refresh?.cancel()
        refresh = Task { [weak self, library, navigation] in
            guard !Task.isCancelled else { return }
            do {
                try await library.refresh(force: force)
                guard !Task.isCancelled, self?.navigation === navigation, navigation.reorder == nil else { return }
                switch navigation.screen {
                case .library(let page):
                    let focus = navigation.focus
                    navigation.showScripts(library.files, page: page.index)
                    if let focus, navigation.controls.contains(focus) { navigation.focus = focus }
                case .scriptActions(let file, _):
                    navigation.refresh(library.files, replacing: file, with: file.url)
                default: break
                }
            } catch {
                guard !Task.isCancelled, self?.isOpen == true, self?.navigation === navigation else { return }
                if startingAtLibrary, !library.hasLoaded, case .library = navigation.screen {
                    navigation.fallbackToHome()
                }
                NSAlert(error: error).runModal()
            }
        }
    }

    func finishReturn() {
        alphaValue = 1
        isMorphing = false
        makeKeyAndOrderFront(nil)
        if let contentView { contentView.updateTrackingAreas() }
    }

    /// Requests a return from Settings or the tour. A visible wheel keeps its page
    /// and position. A fresh presentation starts at Home.
    func returnAfterClosing(_ window: NSWindow, onSelect: ((WheelOption) -> Void)? = nil) {
        if let onSelect { self.onSelect = onSelect }
        pendingReturn?.cancel()
        pendingReturn = Task { @MainActor [weak self, weak window] in
            // Closing the last regular window makes AppKit deactivate asynchronously.
            // Taking focus before that completes would immediately dismiss the wheel.
            if NSApp.activationPolicy() == .accessory && NSApp.isActive {
                for await _ in NotificationCenter.default.notifications(named: NSApplication.didResignActiveNotification) {
                    break
                }
            }
            guard !Task.isCancelled, let self else { return }
            self.pendingReturn = nil
            guard window?.isVisible != true else { return }
            self.restoreHomeWheel()
        }
    }

    private func restoreHomeWheel() {
        guard let onSelect, !blocksShortcut else { return }
        guard isVisible else {
            present(startingAt: .home, onSelect: onSelect)
            return
        }
        // Losing focus to Settings may have started a collapse. Keep the existing page and position.
        if isDismissing {
            isDismissing = false
            ignoresMouseEvents = false
            withTransaction(Transaction(animation: nil)) { navigation.isPresented = true }
        }
        makeKeyAndOrderFront(nil)
    }

    func restoreScripts() {
        guard let onSelect else { return }
        present(returning: true, onSelect: onSelect)
    }

    /// Starts a wheel presentation. Set `returning` for an editor close to restore
    /// Scripts or reload the previous library page. In that case, call `finishReturn()`
    /// once the editor has relinquished focus.
    func present(
        returning: Bool = false, startingAt start: WheelStartScreen? = nil, onSelect: @escaping (WheelOption) -> Void
    ) {
        pendingReturn?.cancel()
        pendingReturn = nil
        let pointer = NSEvent.mouseLocation
        guard
            let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) })
                ?? NSScreen.main
        else { return }
        let size = CGFloat(Preferences.shared.size)
        let side = size + Self.margin
        entranceLink?.invalidate()
        entranceLink = nil
        isDismissing = false
        ignoresMouseEvents = false
        endDrag(commit: false)
        let previous = navigation
        refresh?.cancel()
        let initial = returning ? WheelStartScreen.home : (start ?? Preferences.shared.wheelStartScreen)
        navigation = WheelNavigation(startingAt: initial) { library.files }
        if initial == .scriptList { reloadScripts(force: false, startingAtLibrary: true) }
        let animate = !returning && motion.duration > 0
        navigation.isPresented = !animate
        alphaValue = 1
        if returning {
            navigation.select(.scripts) { _ in }
            switch previous.screen {
            case .library(let page): showScripts(page: page.index, returning: true)
            case .scriptActions(let file, let page): showScripts(page: page, selected: file, returning: true)
            default: break
            }
            navigation.showsFocus = previous.showsFocus
            if isMorphing { alphaValue = 0 }
        }
        self.onSelect = onSelect
        isClicking = false
        pressedOption = nil
        let center = Preferences.shared.wheelPosition.center(screen: screen.frame, pointer: pointer, diameter: size)
        let host = WheelHostingView(
            rootView: WheelView(navigation: navigation, diameter: size, onActivate: { [weak self] in
                self?.activate($0, showingFocus: true)
            }, onSectorCross: { [weak self] in
                guard let self, self.isOpen, !self.isMorphing, Preferences.shared.hapticFeedback else { return }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            })
            .frame(width: side, height: side))
        host.sizingOptions = []
        contentView = host
        setFrame(
            NSRect(
                x: center.x - side / 2, y: center.y - side / 2,
                width: side, height: side), display: false)
        if returning {
            // The editor is still key inside windowShouldClose. Take focus only after it closes.
            orderFrontRegardless()
        } else {
            makeKeyAndOrderFront(nil)
        }
        // Lay out the collapsed wheel first. SwiftUI onAppear can fire before the panel is visible.
        displayIfNeeded()
        guard animate else { return }
        let link = displayLink(target: self, selector: #selector(startEntrance(_:)))
        entranceLink = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func startEntrance(_ link: CADisplayLink) {
        link.invalidate()
        guard link === entranceLink else { return }
        entranceLink = nil
        guard isVisible else { return }
        withAnimation(motion.expansion) { navigation.isPresented = true }
    }

    func dismiss() {
        guard isOpen, !isMorphing else { return }
        guard navigation.isPresented, let animation = motion.collapse else {
            orderOut(nil)
            return
        }
        endDrag(commit: false)
        isDismissing = true
        ignoresMouseEvents = true
        withAnimation(animation) {
            navigation.isPresented = false
        } completion: { [weak self, navigation] in
            // A new presentation replaces navigation before this animation can finish.
            guard let self, self.navigation === navigation, self.isDismissing else { return }
            self.orderOut(nil)
        }
    }

    override func orderOut(_ sender: Any?) {
        refresh?.cancel()
        entranceLink?.invalidate()
        entranceLink = nil
        isDismissing = true
        isClicking = false
        endDrag(commit: false)
        navigation.isPresented = false
        super.orderOut(sender)
        isDismissing = false
    }

    private func activate(_ option: WheelOption, showingFocus: Bool) {
        guard isOpen, !isMorphing, !isPinned else { return }
        navigation.select(option, showingFocus: showingFocus) { option in
            // A script alert runs a nested event loop; keep the wheel open until the action returns.
            handlingSelection = true
            onSelect?(option)
            handlingSelection = false
            if isOpen && !isMorphing {
                makeKeyAndOrderFront(nil)
            }
        }
    }

    private func option(at location: CGPoint, includeDisabled: Bool = false) -> WheelOption? {
        WheelGeometry.option(at: CGPoint(x: location.x, y: frame.height - location.y),
                             center: CGPoint(x: frame.width / 2, y: frame.height / 2),
                             size: ringFrame.width, screen: navigation.screen, includeDisabled: includeDisabled)
    }

    private func endDrag(commit: Bool) {
        pageTurn?.cancel()
        pageTurn = nil
        navigation.finishReorder(commit: commit) { library.saveOrder($0) }
    }

    private func drag(_ file: ScriptFile, at location: CGPoint) {
        let target = option(at: location, includeDisabled: true)
        let previous = navigation.reorder?.arrow
        let pointer = CGPoint(x: location.x - frame.width / 2, y: frame.height / 2 - location.y)
        navigation.dragScript(file, to: target, at: pointer)
        guard previous != navigation.reorder?.arrow else { return }
        pageTurn?.cancel()
        guard navigation.reorder?.arrow != nil else { return }
        pageTurn = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(500))
                self?.navigation.turnDragPage()
            } catch { return } // Pointer left the arrow or the drag ended.
        }
    }

    override func sendEvent(_ event: NSEvent) {
        guard !isDismissing else { return }
        switch event.type {
        case .leftMouseDown:
            guard !isMorphing, !isPinned else { return }
            navigation.showsFocus = false
            isClicking = true
            pressedOption = option(at: event.locationInWindow)
        case .leftMouseDragged:
            guard isClicking, case .file(let file) = pressedOption,
                  navigation.reorder != nil || event.modifierFlags.contains(.command) else { return }
            drag(file, at: event.locationInWindow)
        case .leftMouseUp:
            guard isClicking else { return }
            isClicking = false
            if let file = navigation.reorder?.file {
                pressedOption = nil
                drag(file, at: event.locationInWindow)
                endDrag(commit: navigation.reorder?.canDrop == true)
                return
            }
            let hit = option(at: event.locationInWindow)
            let selected = hit == pressedOption ? hit : nil
            pressedOption = nil
            if let selected { activate(selected, showingFocus: false) }
            let point = event.locationInWindow
            let distance = hypot(point.x - frame.width / 2, point.y - frame.height / 2)
            let outsideRing = !WheelGeometry.contains(distance: distance, size: ringFrame.width)
            if selected == nil && outsideRing { dismiss() }
        case .keyDown where !isPinned && !isMorphing:
            if navigation.reorder != nil {
                if event.keyCode == 53 { cancelOperation(nil) }
                return
            }
            let modifiers = event.modifierFlags.intersection([.command, .control, .option])
            if modifiers.isEmpty, event.keyCode == 48 {
                navigation.stepFocus(backward: event.modifierFlags.contains(.shift))
            } else if modifiers.isEmpty, [36, 76, 49].contains(event.keyCode), let focus = navigation.focus {
                activate(focus, showingFocus: true)
            } else if modifiers.isEmpty, event.keyCode == 53 {
                cancelOperation(nil)
            } else {
                super.sendEvent(event)
            }
        default:
            super.sendEvent(event)
        }
    }

    override func resignKey() {
        super.resignKey()
        if !isPinned && pendingReturn == nil { dismiss() }
    }

    override func cancelOperation(_ sender: Any?) {
        guard !isPinned, !isMorphing else { return }
        if navigation.reorder != nil {
            isClicking = false
            pressedOption = nil
            endDrag(commit: false)
        } else if case .scriptActions = navigation.screen {
            activate(.back, showingFocus: true)
        } else {
            dismiss()
        }
    }
}

// A nonactivating panel must handle the initial click while another app is active.
private final class WheelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
