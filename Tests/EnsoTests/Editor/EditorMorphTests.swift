import AppKit
import Testing

@testable import Enso

@Test @MainActor func morphCapturesDefaultEditorAtBackingResolution() throws {
    _ = NSApplication.shared
    let bounds = CGRect(origin: .zero, size: WindowMetrics.editorSize)
    let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let view = try #require(window.contentView)
    let image = try #require(EditorMorph.snapshot(of: view))
    let backing = view.convertToBacking(view.bounds)
    #expect(image.width == Int(backing.width))
    #expect(image.height == Int(backing.height))
}

@Test @MainActor func morphScalesEntireLargeViewWithoutResizingIt() throws {
    _ = NSApplication.shared
    let bounds = CGRect(x: 0, y: 0, width: 2400, height: 1350)
    let view = EdgeMarkerView(frame: bounds)
    let image = try #require(EditorMorph.snapshot(of: view))
    #expect(view.bounds == bounds)
    #expect(image.width == 1920 && image.height == 1080)
    let bitmap = NSBitmapImageRep(cgImage: image)
    let edge = try #require(bitmap.colorAt(x: image.width - 5, y: image.height / 2))
    #expect(edge.alphaComponent == 1)
}

private final class EdgeMarkerView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.red.setFill()
        NSRect(x: bounds.maxX - 20, y: 0, width: 20, height: bounds.height).fill()
    }
}
