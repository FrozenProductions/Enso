import Luminare
import SwiftUI

@MainActor
extension EnsoWindow {
    func host(_ content: some View, title: String) {
        self.isRestorable = false
        self.title = title
        self.titleVisibility = .hidden
        self.titlebarAppearsTransparent = true
        self.isOpaque = false
        self.backgroundColor = .clear
        // AppKit’s automatic drag-region scan can assert with hosted Settings content.
        self.isMovableByWindowBackground = false
        // Keep Luminare’s native title-bar buttons above the SwiftUI hosting view.
        let container = NSViewController()
        container.view = NSView(frame: NSRect(origin: .zero, size: self.frame.size))
        let host = NSHostingController(rootView: content)
        host.sizingOptions = []
        host.safeAreaRegions = []
        container.addChild(host)
        host.view.frame = container.view.bounds
        host.view.autoresizingMask = [.width, .height]
        container.view.addSubview(host.view)
        self.contentViewController = container
        self.titleBarButtonConfiguration = .default
    }

    func isHeaderDragLocation(_ location: NSPoint) -> Bool {
        guard let contentView else { return false }
        let point = contentView.convert(location, from: nil)
        let bounds = contentView.bounds
        let distanceFromTop = contentView.isFlipped ? point.y - bounds.minY : bounds.maxY - point.y
        guard bounds.contains(point), distanceFromTop < EnvironmentValues().luminareTitleBarHeight else {
            return false
        }
        return ![NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].contains { kind in
            guard let button = standardWindowButton(kind), !button.isHidden else { return false }
            return button.bounds.contains(button.convert(location, from: nil))
        }
    }
}
