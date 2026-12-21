import AppKit

extension LuauTextView {
    private static let pairs = ["(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'", "`": "`"]

    private var canPair: Bool {
        isEditable && !hasMarkedText() && selectedRanges.count == 1
    }

    /// Returns `true` when pairing, wrapping a selection or stepping over a closer
    /// consumed the key. Otherwise let AppKit handle the original event.
    func handleDelimiter(_ key: String) -> Bool {
        let closing = Self.pairs[key]
        guard closing != nil || Self.pairs.values.contains(key), canPair else { return false }
        let selection = selectedRange()
        let source = string as NSString
        let caret = selection.location
        if selection.length == 0 {
            let context = delimiterContext(in: source, at: caret)
            if caret < source.length, source.substring(with: NSRange(location: caret, length: 1)) == key,
                Self.pairs.values.contains(key), context == nil || context == key || (context == "[" && key == "]")
            {
                let next = NSRange(location: caret + 1, length: 0)
                setSelectedRange(next)
                scrollRangeToVisible(next)
                return true
            }
            guard canOpen(key, in: context) else { return false }
        }
        guard let closing else { return false }
        let wrapped = key + source.substring(with: selection) + closing
        replacePair(selection, with: wrapped, selecting: NSRange(location: caret + 1, length: selection.length))
        return true
    }

    private func canOpen(_ key: String, in context: String?) -> Bool {
        context == nil || (context == "`" && key == "{")
    }

    // A space at the caret belongs to a token only if that string or comment is still open.
    private func delimiterContext(in source: NSString, at caret: Int) -> String? {
        let checkpoint = lexerCheckpoint(at: caret)
        let prefix = source.substring(with: NSRange(checkpoint.start..<caret))
        if prefix.reversed().prefix(while: { $0 == "\\" }).count % 2 == 1 { return "\\" }
        var lexer = LuauLexer(prefix + " ", state: checkpoint.state)
        guard let token = lexer.scan().last, NSMaxRange(token.range) > prefix.utf16.count else { return nil }
        if token.kind == .comment { return "--" }
        guard token.kind == .string else { return nil }
        if token.range.location == 0 {
            switch checkpoint.state.continuation {
            case .bracket: return "["
            case .quoted(let quote): return String(quote)
            case nil: break
            }
        }
        let start = (prefix as NSString).substring(with: NSRange(location: token.range.location, length: 1))
        return start == "}" ? "`" : start
    }

    func deleteEmptyPair() -> Bool {
        guard canPair else { return false }
        let selection = selectedRange()
        let caret = selection.location
        let source = string as NSString
        guard selection.length == 0, caret > 0, caret < source.length else { return false }
        let range = NSRange(location: caret - 1, length: 2)
        let opening = source.substring(with: NSRange(location: range.location, length: 1))
        guard let closing = Self.pairs[opening], source.substring(with: range) == opening + closing else { return false }
        guard canOpen(opening, in: delimiterContext(in: source, at: range.location)) else { return false }
        replacePair(range, with: "", selecting: NSRange(location: range.location, length: 0))
        return true
    }

    private func replacePair(_ range: NSRange, with text: String, selecting selection: NSRange) {
        breakUndoCoalescing()
        insertText(text, replacementRange: range)
        breakUndoCoalescing()
        setSelectedRange(selection)
        scrollRangeToVisible(selection)
    }
}
