import Foundation

/// Scans Luau for highlighting and delimiter pairing. Token ranges are UTF-16
/// offsets in the supplied source, even when scanning only a subrange.
struct LuauLexer {
    struct Token: Equatable {
        enum Kind: CaseIterable { case keyword, literal, number, string, comment, type, function, builtin }
        let kind: Kind
        let range: NSRange
    }

    private static let keywords: [String] = [
        "and", "break", "continue", "do", "else", "elseif", "end", "export", "for", "function",
        "if", "in", "local", "not", "or", "repeat", "return", "then", "type", "until", "while",
    ]
    private static let types: [String] = [
        "any", "boolean", "buffer", "never", "number", "string", "thread", "unknown", "vector",
    ]
    private static let builtins: [String] = [
        "assert", "bit32", "coroutine", "debug", "error", "getmetatable", "ipairs", "math", "next",
        "os", "pairs", "pcall", "print", "rawequal", "rawget", "rawset", "require", "select",
        "setmetatable", "table", "task", "tonumber", "tostring", "typeof", "unpack", "utf8", "warn",
        "xpcall", "game", "script", "workspace", "self",
    ]

    // All recognized names fit in 16 ASCII bytes. Zero padding is unambiguous
    // because NUL cannot occur in an identifier.
    private typealias Name = SIMD16<UInt8>
    private static func key(_ name: String) -> Name {
        precondition(name.utf8.count <= Name.scalarCount)
        var key = Name.zero
        for (index, byte) in name.utf8.enumerated() { key[index] = byte }
        return key
    }

    private static let typeName = key("type")
    private static let names: [Name: Token.Kind] = {
        var names = [Name: Token.Kind]()
        for word in keywords { names[key(word)] = .keyword }
        for word in types { names[key(word)] = .type }
        for word in builtins { names[key(word)] = .builtin }
        for word in ["nil", "false", "true"] { names[key(word)] = .literal }
        return names
    }()

    /// Carry this state into the next line to resume open strings, long comments
    /// and nested interpolation expressions.
    struct State: Equatable {
        enum Continuation: Equatable {
            case bracket(Token.Kind, Int)
            case quoted(Unicode.Scalar)
        }
        var continuation: Continuation?
        var interpolationDepth: [Int] = []
    }

    private let source: NSString
    private let end: Int
    private var index: Int
    private var tokens: [Token] = []
    private(set) var state: State

    init(_ text: String, state: State = State()) {
        self.init(source: text as NSString, range: NSRange(location: 0, length: text.utf16.count), state: state)
    }

    init(source: NSString, range: NSRange, state: State = State()) {
        self.source = source
        index = range.location
        end = NSMaxRange(range)
        self.state = state
    }

    mutating func scan() -> [Token] {
        let start = index
        switch state.continuation {
        case .bracket(let kind, let equals):
            finishBracket(kind, equals: equals)
            emit(kind, from: start)
        case .quoted(let quote):
            quoted(quote, from: start)
        case nil: break
        }
        while index < end {
            let start = index
            let current = peek()
            index += 1
            if current == ascii("-") && take("-") {
                if !take("[") || !longBracket(.comment) {
                    while index < end && peek() != ascii("\n") && peek() != ascii("\r") { index += 1 }
                }
                emit(.comment, from: start)
            } else if current == ascii("[") && longBracket(.string) {
                emit(.string, from: start)
            } else if current == ascii("\"") || current == ascii("'") || current == ascii("`") {
                quoted(Unicode.Scalar(current) ?? "\0", from: start)
            } else if current == ascii("}") && state.interpolationDepth.last == 0 {
                state.interpolationDepth.removeLast()
                quoted("`", from: start)
            } else if isName(current) {
                identifier(from: start, first: current)
            } else if isDigit(current) || (current == ascii(".") && isDigit(peek())) {
                number(from: start)
            } else if !state.interpolationDepth.isEmpty {
                if current == ascii("{") { state.interpolationDepth[state.interpolationDepth.count - 1] += 1 }
                if current == ascii("}") { state.interpolationDepth[state.interpolationDepth.count - 1] -= 1 }
            }
        }
        return tokens
    }

    private mutating func identifier(from start: Int, first: UInt16) {
        var name = Name.zero
        name[0] = UInt8(first)
        while index < end {
            let value = peek()
            guard isName(value) || isDigit(value) else { break }
            if index - start < Name.scalarCount { name[index - start] = UInt8(value) }
            index += 1
        }
        let kind = index - start <= Name.scalarCount ? Self.names[name] : nil
        var next = index
        while next < end {
            let value = unit(at: next)
            guard value == ascii(" ") || value == ascii("\t") else { break }
            next += 1
        }
        let call = next < end && unit(at: next) == ascii("(")
        if call && kind == .keyword && name == Self.typeName {
            emit(.builtin, from: start)
        } else if call && (kind == nil || kind == .type) {
            emit(.function, from: start)
        } else if let kind {
            emit(kind, from: start)
        } else if first >= ascii("A") && first <= ascii("Z") {
            emit(.type, from: start)
        }
    }

    private mutating func number(from start: Int) {
        if unit(at: start) == ascii("0") {
            if take("x") || take("X") {
                while isHexDigit(peek()) { index += 1 }
                emit(.number, from: start)
                return
            }
            if take("b") || take("B") {
                while peek() == ascii("0") || peek() == ascii("1") || peek() == ascii("_") { index += 1 }
                emit(.number, from: start)
                return
            }
        }
        digits()
        if unit(at: start) != ascii(".") && peek() == ascii(".") && peek(1) != ascii(".") {
            index += 1
            digits()
        }
        if take("E") || take("e") {
            if peek() == ascii("+") || peek() == ascii("-") { index += 1 }
            digits()
        }
        emit(.number, from: start)
    }

    private mutating func digits() {
        while isDigit(peek()) || peek() == ascii("_") { index += 1 }
    }

    private mutating func quoted(_ quote: Unicode.Scalar, from start: Int) {
        state.continuation = nil
        while index < end {
            let character = peek()
            if character == ascii("\n") || character == ascii("\r") { break }
            index += 1
            if character == ascii("\\") {
                if index < end {
                    let escaped = peek()
                    index += 1
                    if escaped == ascii("\r") { _ = take("\n") }
                    if index == end && (escaped == ascii("\n") || escaped == ascii("\r")) {
                        state.continuation = .quoted(quote)
                    }
                }
            } else if character == ascii(quote) {
                break
            } else if quote == "`" && character == ascii("{") {
                state.interpolationDepth.append(0)
                break
            }
        }
        emit(.string, from: start)
    }

    private mutating func longBracket(_ kind: Token.Kind) -> Bool {
        let start = index
        while take("=") {}
        let equals = index - start
        guard take("[") else {
            index = start
            return false
        }
        finishBracket(kind, equals: equals)
        return true
    }

    private mutating func finishBracket(_ kind: Token.Kind, equals: Int) {
        state.continuation = .bracket(kind, equals)
        while index < end {
            if take("]") {
                let first = index
                while take("=") {}
                if index - first == equals && take("]") {
                    state.continuation = nil
                    return
                }
            } else {
                index += 1
            }
        }
    }

    private func peek(_ offset: Int = 0) -> UInt16 {
        unit(at: index + offset)
    }

    // Only ASCII has syntactic meaning. Surrogates each consume one UTF-16
    // offset and never match an ASCII delimiter or identifier character.
    private func unit(at offset: Int) -> UInt16 {
        offset < end ? source.character(at: offset) : 0
    }

    private mutating func take(_ character: Unicode.Scalar) -> Bool {
        guard peek() == ascii(character) else { return false }
        index += 1
        return true
    }

    private func ascii(_ character: Unicode.Scalar) -> UInt16 { UInt16(character.value) }

    private func isDigit(_ value: UInt16) -> Bool { value >= ascii("0") && value <= ascii("9") }

    private func isHexDigit(_ value: UInt16) -> Bool {
        isDigit(value) || value == ascii("_")
            || (value >= ascii("A") && value <= ascii("F")) || (value >= ascii("a") && value <= ascii("f"))
    }

    private func isName(_ value: UInt16) -> Bool {
        value == ascii("_") || (value >= ascii("A") && value <= ascii("Z")) || (value >= ascii("a") && value <= ascii("z"))
    }

    private mutating func emit(_ kind: Token.Kind, from start: Int) {
        tokens.append(Token(kind: kind, range: NSRange(location: start, length: index - start)))
    }
}
