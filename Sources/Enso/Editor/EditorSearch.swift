import AppKit
import Observation

@MainActor
@Observable
final class EditorSearch {
    private let editor: LuauTextView
    private(set) var isVisible = false
    private(set) var focusRequest = 0
    private(set) var matches: [NSRange] = []
    private(set) var index = 0
    var query = "" {
        didSet { refresh(reveal: true) }
    }
    var replacement = ""
    private(set) var isReplacing = false

    init(editor: LuauTextView) {
        self.editor = editor
    }

    func show(replacing: Bool = false) {
        isReplacing = replacing
        focusFind()
        guard !isVisible else { return }
        isVisible = true
        let selection = editor.selectedRange()
        if selection.length > 0 {
            query = (editor.string as NSString).substring(with: selection)
        } else {
            refresh(reveal: true)
        }
    }

    func toggleReplace() {
        show(replacing: !isVisible || !isReplacing)
    }

    func focusFind() {
        focusRequest += 1
    }

    func close() {
        guard isVisible else { return }
        isVisible = false
        clearHighlights()
        matches = []
        editor.window?.makeFirstResponder(editor)
    }

    func refresh(reveal: Bool = false) {
        guard isVisible else { return }
        clearHighlights()
        let source = editor.string as NSString
        var results: [NSRange] = []
        var start = 0
        while !query.isEmpty && start < source.length {
            let range = source.range(of: query, options: .literal,
                                     range: NSRange(location: start, length: source.length - start))
            guard range.location != NSNotFound else { break }
            results.append(range)
            start = NSMaxRange(range)
        }
        matches = results
        let caret = editor.selectedRange().location
        index = results.firstIndex { $0.location >= caret } ?? 0
        for (position, range) in results.enumerated() {
            highlight(range, current: position == index)
        }
        if reveal, !results.isEmpty { editor.scrollRangeToVisible(results[index]) }
    }

    func move(backward: Bool = false) {
        guard !matches.isEmpty else { return }
        reveal((index + (backward ? -1 : 1) + matches.count) % matches.count)
    }

    private func reveal(_ position: Int) {
        highlight(matches[index], current: false)
        index = position
        highlight(matches[index], current: true)
        editor.scrollRangeToVisible(matches[index])
    }

    func replace(all: Bool = false) {
        guard !matches.isEmpty else { return }
        let range = all ? NSRange(location: 0, length: editor.string.utf16.count) : matches[index]
        let text = all ? editor.string.replacingOccurrences(of: query, with: replacement, options: .literal) : replacement
        editor.breakUndoCoalescing()
        editor.insertText(text, replacementRange: range)
        editor.breakUndoCoalescing()
        editor.undoManager?.setActionName(all ? "Replace All" : "Replace")
        guard !matches.isEmpty else { return }
        // AppKit can notify observers before it moves the insertion point.
        let end = range.location + text.utf16.count
        reveal(matches.firstIndex { $0.location >= end } ?? 0)
    }

    private func highlight(_ range: NSRange, current: Bool) {
        let color = current ? NSColor.systemOrange : NSColor.systemYellow
        editor.layoutManager?.addTemporaryAttribute(
            .backgroundColor, value: color.withAlphaComponent(current ? 0.65 : 0.28), forCharacterRange: range)
    }

    private func clearHighlights() {
        editor.layoutManager?.removeTemporaryAttribute(
            .backgroundColor, forCharacterRange: NSRange(location: 0, length: editor.string.utf16.count))
    }
}
