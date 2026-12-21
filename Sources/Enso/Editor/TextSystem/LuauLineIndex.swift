/// A gap between two stacks of lexer checkpoints follows the edit location.
/// The tail is stored in reverse order, relative to the document end. Typing
/// near the gap changes its base without visiting the remaining lines.
struct LuauLineIndex: RandomAccessCollection {
    struct Line {
        var offset: Int
        let state: LuauLexer.State
    }

    private var prefix = [Line]()
    private var tail = [Line(offset: 0, state: LuauLexer.State())]
    private(set) var length = 0

    var startIndex: Int { 0 }
    var endIndex: Int { prefix.count + tail.count }

    subscript(index: Int) -> Int {
        index < prefix.count ? prefix[index].offset : length - tail[endIndex - index - 1].offset
    }

    func state(at index: Int) -> LuauLexer.State {
        index < prefix.count ? prefix[index].state : tail[endIndex - index - 1].state
    }

    mutating func replace(_ range: Range<Int>, with lines: [Line], length newLength: Int) {
        if range == startIndex..<endIndex {
            prefix.removeAll(keepingCapacity: true)
            tail.removeAll(keepingCapacity: true)
            length = newLength
            for line in lines.reversed() {
                tail.append(Line(offset: length - line.offset, state: line.state))
            }
            return
        }

        // Move only checkpoints between the last edit and this one. Convert
        // offsets using the old length before switching to the new base.
        while prefix.count > range.upperBound {
            var line = prefix.removeLast()
            line.offset = length - line.offset
            tail.append(line)
        }
        while prefix.count < range.lowerBound {
            var line = tail.removeLast()
            line.offset = length - line.offset
            prefix.append(line)
        }
        tail.removeLast(range.upperBound - prefix.count)
        prefix.removeLast(prefix.count - range.lowerBound)
        prefix.append(contentsOf: lines)
        length = newLength
    }
}
