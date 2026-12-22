import SwiftUI

/// Hosts the wheel without activating Enso. Routes AppKit input to the same
/// navigation state that SwiftUI uses to draw the ring.
final class WheelPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    var ringFrame: CGRect { frame.insetBy(dx: WheelMetrics.panelInset, dy: WheelMetrics.panelInset) }
    let environment: AppEnvironment
    let presentation = WheelPresentation()
    private var preferences: Preferences { environment.preferences }
    var isMorphing: Bool { presentation.state.isMorphing }
    var isOpen: Bool { isVisible && !isDismissing }
    private var isDismissing: Bool { presentation.state.phase == .dismissing }
    var motion: WheelEntrance {
        WheelEntrance(
            milliseconds: preferences.duration,
            reduceMotion: preferences.disableAnimations || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private var navigation = WheelNavigation()
    private var entranceLink: CADisplayLink?
    private var onSelect: ((WheelOption) -> Void)?
    private var handlingSelection = false
    private var actionPending = false
    var isPinned: Bool { handlingSelection || actionPending }
    private let library: ScriptLibrary
    private var refresh: Task<Void, Never>?
    private var input = WheelInputState.idle
    var blocksShortcut: Bool { isMorphing || isPinned || input.isClicking }
    private var pageTurn: Task<Void, Never>?
    private let waitForPageTurn: () async throws -> Void

    init(environment: AppEnvironment = .live,
         waitForPageTurn: @escaping () async throws -> Void = { try await Task.sleep(for: .milliseconds(500)) }) {
        self.waitForPageTurn = waitForPageTurn
        self.environment = environment
        library = environment.library
        let side = WheelMetrics.panelSide(for: WheelMetrics.diameter)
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
                navigation.applyLibrarySnapshot(library.files)
            } catch {
                guard !Task.isCancelled, self?.isOpen == true, self?.navigation === navigation else { return }
                if startingAtLibrary, !library.hasLoaded, case .library = navigation.screen {
                    navigation.fallbackToHome()
                }
                await self?.environment.prompts.report(error, nil)
            }
        }
    }

    func finishReturn() {
        alphaValue = 1
        presentation.state.finishMorph()
        makeKeyAndOrderFront(nil)
        if let contentView { contentView.updateTrackingAreas() }
    }

    func resumeVisibleWheel() {
        // Losing focus to Settings may have started a collapse. Keep the existing page and position.
        if isDismissing {
            presentation.state.endDismissal()
            ignoresMouseEvents = false
            withTransaction(Transaction(animation: nil)) { navigation.isPresented = true }
        }
        makeKeyAndOrderFront(nil)
    }

    var scriptReturn: ScriptReturn {
        ScriptReturn(screen: navigation.screen, showsFocus: navigation.showsFocus)
    }

    func restoreScripts(_ target: ScriptReturn) {
        guard let onSelect else { return }
        present(restoring: target, onSelect: onSelect)
    }

    func present(
        restoring target: ScriptReturn? = nil, startingAt start: WheelStartScreen? = nil,
        onSelect: @escaping (WheelOption) -> Void
    ) {
        presentation.cancelReturn()
        let returning = target != nil
        let pointer = NSEvent.mouseLocation
        guard
            let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) })
                ?? NSScreen.main
        else { return }
        let size = CGFloat(preferences.size)
        let side = WheelMetrics.panelSide(for: size)
        entranceLink?.invalidate()
        entranceLink = nil
        presentation.state.endDismissal()
        ignoresMouseEvents = false
        endDrag(commit: false)
        refresh?.cancel()
        let initial = returning ? WheelStartScreen.home : (start ?? preferences.wheelStartScreen)
        navigation = WheelNavigation()
        if initial == .scriptList {
            navigation.showScripts(library.files)
            reloadScripts(force: false, startingAtLibrary: true)
        }
        let animate = !returning && motion.duration > 0
        navigation.isPresented = !animate
        alphaValue = 1
        if let target {
            navigation.select(.scripts) { _ in }
            if let page = target.page { showScripts(page: page, selected: target.selected, returning: true) }
            navigation.showsFocus = target.showsFocus
            if isMorphing { alphaValue = 0 }
        }
        self.onSelect = onSelect
        input = .idle
        let center = preferences.wheelPosition.center(screen: screen.frame, pointer: pointer, diameter: size)
        let host = WheelHostingView(
            rootView: WheelView(executor: environment.executor, navigation: navigation, diameter: size, onActivate: { [weak self] in
                self?.activate($0, showingFocus: true)
            }, onSectorCross: { [weak self] in
                guard let self, self.isOpen, !self.isMorphing, self.preferences.hapticFeedback else { return }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            })
            .environmentObject(preferences)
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
        presentation.state.beginDismissal()
        let dismissal = presentation.state.dismissalID
        ignoresMouseEvents = true
        withAnimation(animation) {
            navigation.isPresented = false
        } completion: { [weak self] in
            // A resumed wheel can start a second dismissal with the same navigation.
            guard let self, self.isDismissing, self.presentation.state.dismissalID == dismissal else { return }
            self.orderOut(nil)
        }
    }

    override func orderOut(_ sender: Any?) {
        refresh?.cancel()
        entranceLink?.invalidate()
        entranceLink = nil
        presentation.state.beginDismissal()
        input = .idle
        endDrag(commit: false)
        navigation.isPresented = false
        super.orderOut(sender)
        presentation.state.endDismissal()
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

    private func endDrag(commit: Bool) {
        pageTurn?.cancel()
        pageTurn = nil
        navigation.finishReorder(commit: commit) { order in
            refresh?.cancel()
            navigation.persistOrder(order, in: library)
        }
    }

    private func drag(_ file: ScriptFile, at pointer: CGPoint) {
        let previous = navigation.reorder?.arrow
        let target = navigation.layout.slice(at: pointer, size: ringFrame.width, includeDisabled: true)?.option
        navigation.dragScript(file, to: target, at: pointer)
        guard previous != navigation.reorder?.arrow else { return }
        pageTurn?.cancel()
        guard navigation.reorder?.arrow != nil else { return }
        pageTurn = Task { [weak self, waitForPageTurn] in
            do {
                try await waitForPageTurn()
                guard !Task.isCancelled else { return }
                self?.navigation.turnDragPage()
            } catch { return } // Pointer left the arrow or the drag ended.
        }
    }

    override func sendEvent(_ event: NSEvent) {
        guard !isDismissing else { return }
        var offset: CGPoint { WheelGeometry.offset(fromWindowPoint: event.locationInWindow, in: frame.size) }
        switch event.type {
        case .leftMouseDown:
            guard !isMorphing, !isPinned else { return }
            navigation.showsFocus = false
            input = .pressed(navigation.layout.slice(at: offset, size: ringFrame.width)?.option)
        case .leftMouseDragged:
            guard let file = input.dragSource(command: event.modifierFlags.contains(.command),
                                              dragging: navigation.reorder != nil) else { return }
            drag(file, at: offset)
        case .leftMouseUp:
            let pointer = offset
            let hit = navigation.layout.slice(at: pointer, size: ringFrame.width)?.option
            let inside = WheelGeometry.contains(distance: hypot(pointer.x, pointer.y), size: ringFrame.width)
            switch input.release(over: hit, insideRing: inside, dragging: navigation.reorder?.file) {
            case .activate(let option): activate(option, showingFocus: false)
            case .drop(let file):
                drag(file, at: pointer)
                endDrag(commit: navigation.reorder?.canDrop == true)
            case .dismiss: dismiss()
            case .ignore: break
            }
        case .keyDown where !isPinned && !isMorphing:
            switch WheelKeyCommand.classify(event.keyCode, flags: event.modifierFlags, dragging: navigation.reorder != nil) {
            case .step(let backward): navigation.stepFocus(backward: backward)
            case .activate:
                guard let focus = navigation.focus else { return super.sendEvent(event) }
                activate(focus, showingFocus: true)
            case .cancel, .cancelDrag: cancelOperation(nil)
            case .consume: break
            case nil: super.sendEvent(event)
            }
        default:
            super.sendEvent(event)
        }
    }

    override func resignKey() {
        super.resignKey()
        if presentation.state.dismissOnResign(pinned: isPinned) { dismiss() }
    }

    override func cancelOperation(_ sender: Any?) {
        guard !isPinned, !isMorphing else { return }
        if navigation.reorder != nil {
            input = .idle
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
