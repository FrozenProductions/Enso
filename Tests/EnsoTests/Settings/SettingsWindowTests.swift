import AppKit
import Luminare
import SwiftUI
import Testing

@testable import Enso

@Test @MainActor func settingsHeaderDragRegionExcludesWindowControlsAndBody() throws {
    _ = NSApplication.shared
    let settings = SettingsWindow()
    let window = try #require(settings.window as? SettingsStyledWindow)
    #expect(!window.isMovableByWindowBackground)
    let content = try #require(window.contentView)
    let header = EnvironmentValues().luminareTitleBarHeight
    func location(_ distanceFromTop: CGFloat) -> NSPoint {
        let y = content.isFlipped ? content.bounds.minY + distanceFromTop : content.bounds.maxY - distanceFromTop
        return content.convert(NSPoint(x: content.bounds.midX, y: y), to: nil)
    }

    #expect(window.isHeaderDragLocation(location(header / 2)))
    #expect(!window.isHeaderDragLocation(location(header + 10)))

    for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        let button = try #require(window.standardWindowButton(type))
        let center = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        #expect(!window.isHeaderDragLocation(button.convert(center, to: nil)))
    }
}
