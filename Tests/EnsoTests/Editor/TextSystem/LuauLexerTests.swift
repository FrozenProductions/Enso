import Foundation
import Testing

@testable import Enso

private func highlights(_ source: String) -> [LuauLexer.Token.Kind: [String]] {
    var lexer = LuauLexer(source)
    let text = source as NSString
    return Dictionary(grouping: lexer.scan(), by: \.kind).mapValues { tokens in
        tokens.map { text.substring(with: $0.range) }
    }
}

@Test func typedFunction() {
    let tokens = highlights("""
        export type Result = { name: string, value: number }
        local function count(value: number): number
            return if value > 0 then value else 0
        end
        """)
    #expect(
        tokens[.keyword] == [
            "export", "type", "local", "function", "return", "if", "then", "else", "end",
        ])
    #expect(tokens[.type] == ["Result", "string", "number", "number", "number"])
    #expect(tokens[.function] == ["count"])
}

@Test func commentsAndStrings() {
    #expect(highlights("print([[-- raw]])")[.string] == ["[[-- raw]]"])
    let tokens = highlights(#"""
        --!strict
        local text = "😀 \"-- not a comment" -- line
        --[=[ if [[nested]]
        end ]=]
        print([==[-- raw ]=] text]==])
        """#)
    #expect(tokens[.comment] == ["--!strict", "-- line", "--[=[ if [[nested]]\nend ]=]"])
    #expect(tokens[.keyword] == ["local"])
    #expect(tokens[.builtin] == ["print"])
    #expect(tokens[.string] == [#""😀 \"-- not a comment""#, "[==[-- raw ]=] text]==]"])
}

@Test func interpolatedString() {
    let tokens = highlights("`Total {math.floor({42}[1])} and {`nested {true}`}`")
    #expect(tokens[.number] == ["42", "1"])
    #expect(tokens[.literal] == ["true"])
    #expect(tokens[.function] == ["floor"])
    #expect(tokens[.string]?.last == "}`")
}

@Test func numericForms() {
    let tokens = highlights("0xFE_FF 0b10_01 1_000 2.4e-3 .5 123..name")
    #expect(tokens[.number] == ["0xFE_FF", "0b10_01", "1_000", "2.4e-3", ".5", "123"])
}

@Test func incompleteInput() {
    #expect(highlights("local x = [=[still typing")[.string] == ["[=[still typing"])
    #expect(highlights("--[[unfinished")[.comment] == ["--[[unfinished"])
    #expect(highlights("'open\nlocal y")[.keyword] == ["local"])
    #expect(highlights("value[1] = nil")[.literal] == ["nil"])
}

@Test func identifierLookupIsExactAndCallSensitive() {
    let source = "😀 type type\t( Type( typeof( number( string LOCAL local localName print0123456789012345 true("
    let tokens = highlights(source)
    #expect(tokens[.keyword] == ["type", "local"])
    #expect(tokens[.builtin] == ["type", "typeof"])
    #expect(tokens[.function] == ["Type", "number"])
    #expect(tokens[.type] == ["string", "LOCAL"])
    #expect(tokens[.literal] == ["true"])
    var lexer = LuauLexer(source)
    #expect(lexer.scan().first?.range == NSRange(location: 3, length: 4))
}
