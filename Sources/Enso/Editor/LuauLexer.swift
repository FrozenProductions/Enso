import Foundation

// UTF-16 offsets match NSTextView, including when a string contains emoji.
struct LuauLexer {
    struct Token: Equatable {
        enum Kind: CaseIterable { case keyword, literal, number, string, comment, type, function, builtin }
        let kind: Kind
        let range: NSRange
    }

    private static let keywords: Set<String> = [
        "and", "break", "continue", "do", "else", "elseif", "end", "export", "for", "function",
        "if", "in", "local", "not", "or", "repeat", "return", "then", "type", "until", "while",
    ]
    private static let types: Set<String> = [
        "any", "boolean", "buffer", "never", "number", "string", "thread", "unknown", "vector",
    ]
    private static let builtins: Set<String> = [
        "assert", "bit32", "coroutine", "debug", "error", "getmetatable", "ipairs", "math", "next",
        "os", "pairs", "pcall", "print", "rawequal", "rawget", "rawset", "require", "select",
        "setmetatable", "table", "task", "tonumber", "tostring", "typeof", "unpack", "utf8", "warn",
        "xpcall", "game", "script", "workspace", "self",
    ]

    private let source: [UInt16]
    private var index = 0
    private var tokens: [Token] = []
    private var interpolationDepth: [Int] = []

    init(_ text: String) {
        source = Array(text.utf16)
    }

    mutating func scan() -> [Token] {
        while index < source.count {
            let start = index
            let current = peek()
            index += 1
            if current == "-" && take("-") {
                if !take("[") || !longBracket() {
                    while index < source.count && peek() != "\n" && peek() != "\r" { index += 1 }
                }
                emit(.comment, from: start)
            } else if current == "[" && longBracket() {
                emit(.string, from: start)
            } else if current == "\"" || current == "'" || current == "`" {
                quoted(current, from: start)
            } else if current == "}" && interpolationDepth.last == 0 {
                interpolationDepth.removeLast()
                quoted("`", from: start)
            } else if isName(current) {
                identifier(from: start)
            } else if isDigit(current) || (current == "." && isDigit(peek())) {
                number(from: start)
            } else if !interpolationDepth.isEmpty {
                if current == "{" { interpolationDepth[interpolationDepth.count - 1] += 1 }
                if current == "}" { interpolationDepth[interpolationDepth.count - 1] -= 1 }
            }
        }
        return tokens
    }

    private mutating func identifier(from start: Int) {
        while isName(peek()) || isDigit(peek()) { index += 1 }
        let name = String(decoding: source[start..<index], as: UTF16.self)
        var next = index
        while next < source.count && (scalar(at: next) == " " || scalar(at: next) == "\t") { next += 1 }
        let call = next < source.count && scalar(at: next) == "("
        if name == "nil" || name == "false" || name == "true" {
            emit(.literal, from: start)
        } else if (name == "type" && call) || Self.builtins.contains(name) {
            emit(.builtin, from: start)
        } else if Self.keywords.contains(name) {
            emit(.keyword, from: start)
        } else if call {
            emit(.function, from: start)
        } else if Self.types.contains(name) || ("A"..."Z" as ClosedRange<Unicode.Scalar>).contains(scalar(at: start)) {
            emit(.type, from: start)
        }
    }

    private mutating func number(from start: Int) {
        if scalar(at: start) == "0" {
            if take("x") || take("X") {
                while isDigit(peek()) || ("A"..."F" as ClosedRange<Unicode.Scalar>).contains(peek())
                    || ("a"..."f" as ClosedRange<Unicode.Scalar>).contains(peek()) || peek() == "_"
                {
                    index += 1
                }
                emit(.number, from: start)
                return
            }
            if take("b") || take("B") {
                while peek() == "0" || peek() == "1" || peek() == "_" { index += 1 }
                emit(.number, from: start)
                return
            }
        }
        digits()
        if scalar(at: start) != "." && peek() == "." && peek(1) != "." {
            index += 1
            digits()
        }
        if take("E") || take("e") {
            if peek() == "+" || peek() == "-" { index += 1 }
            digits()
        }
        emit(.number, from: start)
    }

    private mutating func digits() {
        while isDigit(peek()) || peek() == "_" { index += 1 }
    }

    private mutating func quoted(_ quote: Unicode.Scalar, from start: Int) {
        while index < source.count {
            let character = peek()
            if character == "\n" || character == "\r" { break }
            index += 1
            if character == "\\" {
                if index < source.count { index += 1 }
            } else if character == quote {
                break
            } else if quote == "`" && character == "{" {
                interpolationDepth.append(0)
                break
            }
        }
        emit(.string, from: start)
    }

    private mutating func longBracket() -> Bool {
        let start = index
        while take("=") {}
        let equals = index - start
        guard take("[") else {
            index = start
            return false
        }
        while index < source.count {
            if take("]") {
                let first = index
                while take("=") {}
                if index - first == equals && take("]") { break }
            } else {
                index += 1
            }
        }
        return true
    }

    private func peek(_ offset: Int = 0) -> Unicode.Scalar {
        scalar(at: index + offset)
    }

    private func scalar(at offset: Int) -> Unicode.Scalar {
        guard offset < source.count else { return "\0" }
        return Unicode.Scalar(source[offset]) ?? "\u{FFFD}"
    }

    private mutating func take(_ character: Unicode.Scalar) -> Bool {
        guard peek() == character else { return false }
        index += 1
        return true
    }

    private func isDigit(_ value: Unicode.Scalar) -> Bool { ("0"..."9" as ClosedRange<Unicode.Scalar>).contains(value) }

    private func isName(_ value: Unicode.Scalar) -> Bool {
        value == "_" || ("A"..."Z" as ClosedRange<Unicode.Scalar>).contains(value)
            || ("a"..."z" as ClosedRange<Unicode.Scalar>).contains(value)
    }

    private mutating func emit(_ kind: Token.Kind, from start: Int) {
        tokens.append(Token(kind: kind, range: NSRange(location: start, length: index - start)))
    }
}
