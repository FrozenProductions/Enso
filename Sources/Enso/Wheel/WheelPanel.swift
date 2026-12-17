import SwiftUI

final class WheelPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    private static let margin: CGFloat = 80

    var ringFrame: CGRect { frame.insetBy(dx: Self.margin / 2, dy: Self.margin / 2) }
    var isMorphing = false

    var isOpen: Bool { isVisible && !isDismissing }
    private var isDismissing = false
    private var motion: WheelEntrance {
        WheelEntrance(
            milliseconds: Preferences.shared.duration,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private var navigation = WheelNavigation()
    private var entranceLink: CADisplayLink?
    private var onSelect: ((WheelOption) -> Void)?
    private(set) var isPinned = false
    private var isClicking = false
    var blocksShortcut: Bool { isMorphing || isPinned || isClicking }
    private var pressedOption: WheelOption?

    init() {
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

    func showScripts(page: Int = 0, selected: ScriptFile? = nil) {
        do {
            navigation.showScripts(try ScriptStore().list(), page: page, selected: selected)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func refreshScripts(after file: ScriptFile, target: URL?) {
        do { navigation.refresh(try ScriptStore().list(), replacing: file, with: target) }
        catch { NSAlert(error: error).runModal() }
    }

    func finishReturn() {
        alphaValue = 1
        isMorphing = false
        makeKeyAndOrderFront(nil)
        if let contentView { contentView.updateTrackingAreas() }
    }

    func restoreScripts() {
        guard let onSelect else { return }
        present(returning: true, onSelect: onSelect)
    }

    func present(
        returning: Bool = false, startingAt start: WheelStartScreen? = nil, onSelect: @escaping (WheelOption) -> Void
    ) {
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
        let previous = navigation
        navigation = WheelNavigation(startingAt: returning ? .home : (start ?? Preferences.shared.wheelStartScreen))
        let animate = !returning && motion.duration > 0
        navigation.isPresented = !animate
        alphaValue = 1
        if returning {
            navigation.select(.scripts) { _ in }
            switch previous.screen {
            case .library(let page): showScripts(page: page.index)
            case .scriptActions(let file, let page): showScripts(page: page, selected: file)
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
        entranceLink?.invalidate()
        entranceLink = nil
        isDismissing = true
        isClicking = false
        navigation.isPresented = false
        super.orderOut(sender)
        isDismissing = false
    }

    private func activate(_ option: WheelOption, showingFocus: Bool) {
        guard isOpen, !isMorphing, !isPinned else { return }
        navigation.select(option, showingFocus: showingFocus) { option in
            // A script alert runs a nested event loop; keep the wheel open until the action returns.
            isPinned = true
            onSelect?(option)
            isPinned = false
            if isOpen && !isMorphing {
                makeKeyAndOrderFront(nil)
            }
        }
    }

    private func option(at location: CGPoint) -> WheelOption? {
        WheelGeometry.option(at: CGPoint(x: location.x, y: frame.height - location.y),
                             center: CGPoint(x: frame.width / 2, y: frame.height / 2),
                             size: ringFrame.width, screen: navigation.screen)
    }

    override func sendEvent(_ event: NSEvent) {
        guard !isDismissing else { return }
        switch event.type {
        case .leftMouseDown:
            guard !isMorphing, !isPinned else { return }
            navigation.showsFocus = false
            isClicking = true
            pressedOption = option(at: event.locationInWindow)
        case .leftMouseUp:
            guard isClicking else { return }
            isClicking = false
            let hit = option(at: event.locationInWindow)
            let selected = hit == pressedOption ? hit : nil
            pressedOption = nil
            if let selected { activate(selected, showingFocus: false) }
            let point = event.locationInWindow
            let distance = hypot(point.x - frame.width / 2, point.y - frame.height / 2)
            let outsideRing = !WheelGeometry.contains(distance: distance, size: ringFrame.width)
            if selected == nil && outsideRing { dismiss() }
        case .keyDown where !isPinned && !isMorphing:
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
        if !isPinned { dismiss() }
    }

    override func cancelOperation(_ sender: Any?) {
        guard !isPinned, !isMorphing else { return }
        if case .scriptActions = navigation.screen {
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
