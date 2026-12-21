import AppKit

/// The logical lines touched by a selection. Keeping the last separator separate
/// lets a block move to the end of the document without adding a trailing newline.
private struct LineBlock {
    var start = 0
    var end = 0
    var contentEnd = 0

    init(_ source: NSString, _ selection: NSRange) {
        source.getLineStart(&start, end: &end, contentsEnd: &contentEnd, for: selection)
    }

    var range: NSRange { NSRange(start..<end) }
    var content: NSRange { NSRange(start..<contentEnd) }
    var separator: NSRange { NSRange(contentEnd..<end) }
}

extension LuauTextView {
    func handleLineCommand(_ event: NSEvent) -> Bool {
        guard isEditable, !hasMarkedText() else { return false }
        let flags = event.modifierFlags.intersection([.command, .shift, .control, .option])
        if flags == .option {
            switch event.specialKey {
            case .upArrow: moveLines(up: true)
            case .downArrow: moveLines(up: false)
            default: return false
            }
            return true
        }
        let key = event.charactersIgnoringModifiers?.lowercased()
        switch (flags, key) {
        case (.command, "/"): toggleLineComments()
        case (.command, "l"):
            let lines = (string as NSString).lineRange(for: selectedRange())
            setSelectedRange(lines)
            scrollRangeToVisible(lines)
        case ([.command, .shift], "d"): duplicateLines()
        case ([.command, .shift], "k"): deleteLines()
        default: return false
        }
        return true
    }

    private func editLines(_ range: NSRange, with replacement: String, selecting selection: NSRange, name: String) {
        breakUndoCoalescing()
        insertText(replacement, replacementRange: range)
        breakUndoCoalescing()
        undoManager?.setActionName(name)
        setSelectedRange(selection)
        scrollRangeToVisible(selection)
    }

    private func duplicateLines() {
        let source = string as NSString
        var selection = selectedRange()
        let lines = LineBlock(source, selection)
        var copy = source.substring(with: lines.range)
        if lines.separator.length == 0 {
            let nearby = LineBlock(source, NSRange(location: max(0, lines.start - 1), length: 0))
            let separator = source.substring(with: nearby.separator)
            copy = (separator.isEmpty ? "\n" : separator) + copy
        }
        selection.location += copy.utf16.count
        editLines(NSRange(location: lines.end, length: 0), with: copy, selecting: selection, name: "Duplicate Lines")
    }

    private func deleteLines() {
        let source = string as NSString
        let lines = LineBlock(source, selectedRange())
        var start = lines.start
        if lines.separator.length == 0, start > 0 {
            start = LineBlock(source, NSRange(location: start - 1, length: 0)).contentEnd
        }
        guard start < lines.end else { return }
        editLines(NSRange(start..<lines.end), with: "", selecting: NSRange(location: start, length: 0), name: "Delete Lines")
    }

    private func moveLines(up: Bool) {
        let source = string as NSString
        var selection = selectedRange()
        let lines = LineBlock(source, selection)
        guard up ? lines.start > 0 : lines.separator.length > 0 else { return }
        let neighbor = LineBlock(source, NSRange(location: up ? lines.start - 1 : lines.end, length: 0))
        let (first, last) = up ? (neighbor, lines) : (lines, neighbor)
        let swapped = source.substring(with: last.content) + source.substring(with: first.separator)
            + source.substring(with: first.content)
        let includesSeparator = NSMaxRange(selection) > lines.contentEnd
        selection.location += up ? -neighbor.range.length : neighbor.content.length + first.separator.length
        if includesSeparator {
            let newEnd = up ? first.start + lines.content.length + first.separator.length : last.end
            selection.length = newEnd - selection.location
        }
        editLines(NSRange(first.start..<last.contentEnd), with: swapped, selecting: selection, name: "Move Lines")
    }

    private func toggleLineComments() {
        let source = string as NSString
        var selection = selectedRange()
        let block = source.lineRange(for: selection)
        var prefixes: [NSRange] = []
        var cursor = block.location
        repeat {
            let line = LineBlock(source, NSRange(location: cursor, length: 0))
            let text = source.substring(with: line.content)
            let indent = text.prefix { $0 == " " || $0 == "\t" }.utf16.count
            let body = text.dropFirst(indent)
            if !body.isEmpty || line.range == block {
                let length = body.hasPrefix("-- ") ? 3 : body.hasPrefix("--") ? 2 : 0
                prefixes.append(NSRange(location: cursor + indent, length: length))
            }
            cursor = line.end
        } while cursor < NSMaxRange(block)
        guard !prefixes.isEmpty else { return }
        let uncomment = prefixes.allSatisfy { $0.length > 0 }
        let marker = uncomment ? "" : "-- "
        let result = NSMutableString(string: source.substring(with: block))
        for prefix in prefixes.reversed() {
            let removed = uncomment ? prefix.length : 0
            result.replaceCharacters(in: NSRange(location: prefix.location - block.location, length: removed), with: marker)
            func adjusted(_ offset: Int) -> Int {
                guard offset >= prefix.location else { return offset }
                return max(prefix.location, offset - removed) + marker.utf16.count
            }
            selection = NSRange(adjusted(selection.location)..<adjusted(NSMaxRange(selection)))
        }
        editLines(block, with: result as String, selecting: selection, name: "Toggle Comment")
    }
}
