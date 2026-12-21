import Foundation

/// Caches UTF-16 line starts and the lexer state entering each logical line.
/// The ruler and Go to Line share this index even when coloring is off.
struct LuauHighlighting {
    /// A TextKit edit in UTF-16 units. `range` covers the replacement in the new
    /// text and `delta` is the new document length minus the old length.
    struct Edit {
        let range: NSRange
        let delta: Int
    }

    private(set) var starts = [0]
    private var states = [LuauLexer.State()]
    private var length = 0

    func checkpoint(at offset: Int) -> (start: Int, state: LuauLexer.State) {
        let line = LineNumberRuler.currentLine(in: starts, offset: offset)
        return (starts[line], states[line])
    }

    /// Returns the range whose old colors must be cleared and its replacement tokens.
    /// Even a single quote can affect later lines until the lexer reaches a matching
    /// checkpoint. Pass `nil` for a full rebuild, including when enabling coloring.
    mutating func update(_ source: NSString, edit: Edit?, enabled: Bool) -> (range: NSRange, tokens: [LuauLexer.Token]) {
        let first: Int
        let delta: Int
        var suffix: Int
        if let edit, length + edit.delta == source.length {
            // A change next to CR or LF can split or join a line ending.
            first = LineNumberRuler.currentLine(in: starts, offset: max(0, edit.range.location - 1))
            delta = edit.delta
            suffix = LineNumberRuler.firstLine(in: starts, atOrAfter: NSMaxRange(edit.range) - delta + 1)
        } else {
            first = 0
            delta = 0
            suffix = starts.count
        }

        let start = starts[first]
        var cursor = start
        var state = states[first]
        var newStarts = [Int]()
        var newStates = [LuauLexer.State]()
        var tokens = [LuauLexer.Token]()
        while true {
            // Only reuse the tail when both the old line boundary and its input state agree.
            while suffix < starts.count && starts[suffix] + delta < cursor { suffix += 1 }
            if suffix < starts.count, starts[suffix] + delta == cursor, states[suffix] == state { break }
            newStarts.append(cursor)
            newStates.append(state)
            guard cursor < source.length else {
                suffix = starts.count
                break
            }
            var end = 0
            var contentsEnd = 0
            source.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: cursor, length: 0))
            if enabled {
                let range = NSRange(location: cursor, length: end - cursor)
                var lexer = LuauLexer(source: source, range: range, state: state)
                tokens.append(contentsOf: lexer.scan())
                state = lexer.state
            }
            cursor = end
            if end == contentsEnd {
                suffix = starts.count
                break
            }
        }
        if delta != 0 {
            for index in suffix..<starts.count { starts[index] += delta }
        }
        starts.replaceSubrange(first..<suffix, with: newStarts)
        states.replaceSubrange(first..<suffix, with: newStates)
        length = source.length
        return (NSRange(location: start, length: cursor - start), tokens)
    }
}
