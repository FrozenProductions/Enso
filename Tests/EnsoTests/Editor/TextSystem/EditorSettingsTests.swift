import AppKit
import Testing

@testable import Enso

@Test func relativeNumbersFollowLogicalLines() {
    let source = "a\r\n😀b\n\n" as NSString
    var lines = LuauHighlighting()
    #expect(Array(lines.starts) == [0])
    _ = lines.update("a\nb", edit: nil, enabled: false)
    #expect(Array(lines.starts) == [0, 2])
    _ = lines.update(source, edit: nil, enabled: false)
    let starts = lines.starts
    #expect(Array(starts) == [0, 3, 7, 8])
    #expect(LineNumberRuler.firstLine(in: starts, atOrAfter: 3) == 1)
    #expect(LineNumberRuler.firstLine(in: starts, atOrAfter: 5) == 2)
    #expect(LineNumberRuler.firstLine(in: [0], atOrAfter: 3) == 1)
    #expect(LineNumberRuler.currentLine(in: starts, offset: 0) == 0)
    #expect(LineNumberRuler.currentLine(in: starts, offset: 5) == 1)
    #expect(LineNumberRuler.currentLine(in: starts, offset: source.length) == 3)
    #expect(starts.indices.map { LineNumberRuler.number(at: $0, relativeTo: 2) } == [2, 1, 3, 1])
    #expect(starts.indices.map { LineNumberRuler.number(at: $0, relativeTo: nil) } == [1, 2, 3, 4])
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

@Test @MainActor func syntaxThemeRecolorsAnOpenDocumentWithoutChangingSelection() throws {
    _ = NSApplication.shared
    let editor = LuauTextView(frame: .zero)
    editor.configure()
    editor.load("local x = 1")
    let selection = NSRange(location: 6, length: 1)
    editor.setSelectedRange(selection)
    let layout = try #require(editor.layoutManager)
    var colors: [NSColor] = []
    for theme in SyntaxTheme.allCases {
        var options = editor.options
        options.syntaxTheme = theme
        editor.apply(options)
        let color = try #require(layout.temporaryAttribute(
            .foregroundColor, atCharacterIndex: 0, effectiveRange: nil) as? NSColor)
        #expect(!colors.contains(color))
        colors.append(color)
        #expect(editor.selectedRange() == selection)
        #expect(editor.string == "local x = 1")
    }
}
