import AppKit
import Testing

@testable import Enso

@Test func relativeNumbersFollowLogicalLines() {
    let source = "a\r\n😀b\n\n" as NSString
    var lines = LuauHighlighting()
    #expect(lines.starts == [0])
    _ = lines.update("a\nb", edit: nil, enabled: false)
    #expect(lines.starts == [0, 2])
    _ = lines.update(source, edit: nil, enabled: false)
    let starts = lines.starts
    #expect(starts == [0, 3, 7, 8])
    #expect(LineNumberRuler.firstLine(in: starts, atOrAfter: 3) == 1)
    #expect(LineNumberRuler.firstLine(in: starts, atOrAfter: 5) == 2)
    #expect(LineNumberRuler.firstLine(in: [0], atOrAfter: 3) == 1)
    #expect(LineNumberRuler.currentLine(in: starts, offset: 0) == 0)
    #expect(LineNumberRuler.currentLine(in: starts, offset: 5) == 1)
    #expect(LineNumberRuler.currentLine(in: starts, offset: source.length) == 3)
    #expect(starts.indices.map { LineNumberRuler.number(at: $0, relativeTo: 2) } == [2, 1, 3, 1])
    #expect(starts.indices.map { LineNumberRuler.number(at: $0, relativeTo: nil) } == [1, 2, 3, 4])
}

@Test @MainActor func editorPreferencePersistenceAndReset() throws {
    try withTemporaryDefaults { defaults in
        defaults.set(0.42, forKey: "glassDimming")
        let preferences = EditorPreferences(defaults: defaults)
        #expect(preferences.options.closeAfterSaving)
        preferences.options.closeAfterSaving = false
        preferences.options.fontFamily = "Menlo"
        preferences.options.fontSize = 21
        preferences.options.relativeNumbers = true
        preferences.options.wrapLongLines = false
        let restored = EditorPreferences(defaults: defaults)
        #expect(restored.options == preferences.options)
        restored.reset()
        #expect(EditorPreferences(defaults: defaults).options == EditorOptions())
        #expect(defaults.double(forKey: "glassDimming") == 0.42)
    }
}

@Test @MainActor func editorFontChangesUpdateExistingTextAndTyping() throws {
    _ = NSApplication.shared
    let families = EditorOptions().availableFontFamilies
    #expect(families.contains("Menlo"))
    #expect(!families.contains("Helvetica"))
    let editor = LuauTextView(frame: .zero)
    editor.configure()
    editor.load("return 1")
    editor.apply(EditorOptions(fontFamily: "Menlo"))
    let storage = try #require(editor.textStorage)
    #expect((storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.familyName == "Menlo")
    #expect((editor.typingAttributes[.font] as? NSFont)?.familyName == "Menlo")
    let fallback = EditorOptions(fontSize: 19).codeFont
    #expect(EditorOptions(fontFamily: "Missing Enso Font", fontSize: 19).codeFont == fallback)
    #expect(EditorOptions(fontFamily: "Helvetica", fontSize: 19).codeFont == fallback)
}

@Test @MainActor func editorIndentationOptions() {
    _ = NSApplication.shared
    let editor = LuauTextView(frame: .zero)
    editor.configure()
    editor.apply(EditorOptions(tabWidth: 2, insertSpaces: true))
    editor.insertTab(nil)
    editor.insertNewline(nil)
    #expect(editor.string == "  \n  ")
    editor.apply(EditorOptions(autoIndent: false))
    editor.insertNewline(nil)
    #expect(editor.string == "  \n  \n")
}

@Test @MainActor func editorSettingsPreserveEdits() throws {
    _ = NSApplication.shared
    let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 400, height: 240), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let editor = LuauTextView(frame: window.frame)
    window.contentView = editor
    editor.configure()
    editor.load("local x = 1")
    editor.insertText("-- ", replacementRange: NSRange(location: 0, length: 0))
    let selected = editor.selectedRange()
    let undo = try #require(editor.undoManager)
    editor.breakUndoCoalescing()
    editor.apply(EditorOptions(fontSize: 20, lineSpacing: 8, syntaxHighlighting: false))
    #expect(editor.string == "-- local x = 1")
    #expect(editor.selectedRange() == selected)
    undo.undo()
    #expect(editor.string == "local x = 1")
}

@Test @MainActor func legacyEditorPreferencesKeepTheirValuesAndEnableWrapping() throws {
    try withTemporaryDefaults { defaults in
        let oldOptions: [String: Any] = [
            "showLineNumbers": false, "relativeNumbers": true, "fontSize": 21.0,
            "lineSpacing": 6.0, "syntaxHighlighting": false, "tabWidth": 2.0,
            "insertSpaces": true, "autoIndent": false,
        ]
        defaults.set(
            try PropertyListSerialization.data(fromPropertyList: oldOptions, format: .binary, options: 0),
            forKey: "editorOptions")
        let options = EditorPreferences(defaults: defaults).options
        #expect(options == EditorOptions(
            showLineNumbers: false, relativeNumbers: true, fontSize: 21,
            lineSpacing: 6, syntaxHighlighting: false, tabWidth: 2, insertSpaces: true, autoIndent: false))
        #expect(options.wrapLongLines)
        #expect(options.closeAfterSaving)
    }
}

@Test @MainActor func editorWrapOptionScrollsWithoutChangingTextOrUndo() throws {
    _ = NSApplication.shared
    let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 410, height: 240), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let scroll = NSScrollView(frame: try #require(window.contentView).bounds)
    scroll.hasVerticalScroller = true
    window.contentView = scroll
    let editor = LuauTextView(frame: scroll.contentView.bounds)
    editor.configure()
    scroll.documentView = editor
    let original = String(repeating: "local wide_text = 12345 ", count: 40) + "\nreturn 42"
    editor.load(original)
    var edits = 0
    editor.onEdit = {
        edits += 1
        window.isDocumentEdited = true
    }
    editor.insertText("-- ", replacementRange: NSRange(location: 0, length: 0))
    let edited = editor.string
    let selected = editor.selectedRange()
    let editsBeforeWrapChange = edits
    let undo = try #require(editor.undoManager)
    editor.breakUndoCoalescing()

    var options = EditorOptions()
    options.wrapLongLines = false
    editor.apply(options)
    #expect(scroll.hasHorizontalScroller)
    #expect(editor.frame.width > scroll.contentView.bounds.width)
    scroll.contentView.scroll(to: NSPoint(x: 150, y: 0))
    scroll.reflectScrolledClipView(scroll.contentView)
    #expect(scroll.contentView.bounds.minX > 0)

    options.wrapLongLines = true
    editor.apply(options)
    #expect(!scroll.hasHorizontalScroller)
    #expect(abs(editor.frame.width - scroll.contentView.bounds.width) < 1)
    #expect(scroll.contentView.bounds.minX == 0)
    #expect(editor.string.utf8.elementsEqual(edited.utf8))
    #expect(editor.selectedRange() == selected)
    #expect(edits == editsBeforeWrapChange)
    #expect(window.isDocumentEdited)
    undo.undo()
    #expect(editor.string == original)
}

private final class SaveTestWindow: NSWindow {
    var closeCount = 0

    override func performClose(_ sender: Any?) {
        closeCount += 1
    }
}

@Test @MainActor func closeAfterSavingAppliesToBothSavePaths() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        let preferences = EditorPreferences(defaults: defaults)
        try await withTemporaryStore { store in
            let workspace = ScriptWorkspace(store: store, preferences: preferences)
            let window = SaveTestWindow(
                contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            workspace.window = window
            window.contentView = workspace.editor

            for enabled in [true, false] {
                preferences.options.closeAfterSaving = enabled
                window.closeCount = 0
                try #require(workspace.open())
                workspace.editor.insertText("one", replacementRange: workspace.editor.selectedRange())
                workspace.save()
                #expect(workspace.naming == .save)
                workspace.commitName(save: true)
                // The UI save defers closing until the name popover has dismissed.
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
                #expect(window.closeCount == (enabled ? 1 : 0))
                #expect(!workspace.canSave)
                let url = store.directory.appending(component: workspace.name + ".luau")
                #expect(try store.read(url) == "one")
                workspace.editor.insertText("two", replacementRange: NSRange(location: 0, length: 3))
                workspace.save()
                #expect(window.closeCount == (enabled ? 2 : 0))
                #expect(!workspace.canSave)
                #expect(try store.read(url) == "two")
            }
        }
    }
}
