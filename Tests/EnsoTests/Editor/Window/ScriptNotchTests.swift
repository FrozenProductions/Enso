import AppKit
import SwiftUI
import Testing

@testable import Enso

@Test @MainActor func scriptTitleStaysStableDuringExecution() async throws {
    _ = NSApplication.shared
    let workspace = ScriptWorkspace()
    workspace.editor.load("print(1)")
    let title = NSHostingView(rootView: ScriptNotch(workspace: workspace) { _ in }
        .frame(width: 480, height: EditorCard.headerHeight)
        .background(Color.black).environment(\.colorScheme, .dark))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: title.fittingSize),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = title

    func snapshot() throws -> Data {
        title.layoutSubtreeIfNeeded()
        let bitmap = try #require(title.bitmapImageRepForCachingDisplay(in: title.bounds))
        title.cacheDisplay(in: title.bounds, to: bitmap)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    let idle = try snapshot()
    var busy: Data?
    await workspace.execute(confirm: { _, _ in .skipSave }) { _ in
        busy = try snapshot()
        workspace.beginNaming(.rename)
        #expect(workspace.naming == nil)
        throw ExecutorSocket.Failure.detached
    }
    #expect(busy == idle)
    #expect(workspace.notice?.isFailure == true)
    #expect(try snapshot() == idle)
}
