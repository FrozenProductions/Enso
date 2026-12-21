import AppKit
import Testing

@testable import Enso

private func tokenColors(_ tokens: [LuauLexer.Token], length: Int) -> [LuauLexer.Token.Kind?] {
    var colors = [LuauLexer.Token.Kind?](repeating: nil, count: length)
    for token in tokens {
        for offset in token.range.location..<NSMaxRange(token.range) { colors[offset] = token.kind }
    }
    return colors
}

@Test func incrementalHighlightingMatchesFullScan() throws {
    let source = NSMutableString(string: "local a = 1\r\n--[=[🌙\nlocal x = 4\n]=]\nprint(\u{60}a {\n{true}\n} b\u{60})\nreturn a\n")
    var cache = LuauHighlighting()
    let initial = cache.update(source, edit: nil, enabled: true)
    var colors = tokenColors(initial.tokens, length: source.length)
    func change(_ old: String, _ replacement: String) throws {
        let range = source.range(of: old)
        try #require(range.location != NSNotFound)
        source.replaceCharacters(in: range, with: replacement)
        let edited = NSRange(location: range.location, length: replacement.utf16.count)
        let edit = LuauHighlighting.Edit(range: edited, delta: edited.length - range.length)
        let patch = cache.update(source, edit: edit, enabled: true)
        colors.replaceSubrange(range.location..<NSMaxRange(range), with: repeatElement(nil, count: edited.length))
        let changed = patch.range.location..<NSMaxRange(patch.range)
        let updated = tokenColors(patch.tokens, length: source.length)
        colors.replaceSubrange(changed, with: updated[changed])
        var lexer = LuauLexer(source as String)
        #expect(colors == tokenColors(lexer.scan(), length: source.length))
        var fresh = LuauHighlighting()
        _ = fresh.update(source, edit: nil, enabled: false)
        #expect(cache.starts.elementsEqual(fresh.starts))
    }

    try change("1", "123")
    try change("--[=[", "[=[")
    try change("]=]", "]")
    try change("]\nprint", "]=]\nprint")
    try change("\r\n", "\r")
    try change("\r", "\r\n\n")
    try change("{true}", "{false,\n{42}}")
    try change("a {", "a ")
    try change("a \n", "a {\n")
    try change("local x", "\n\nlocal x")
    try change("return a\n", "return 3")
    try change("return 3", "--[[\n")
    try change(source as String, "")
}

@Test func incrementalScanStopsAfterTheChangedLine() {
    let line = "local count = 123\n"
    let source = NSMutableString(string: String(repeating: line, count: 10_000))
    var cache = LuauHighlighting()
    _ = cache.update(source, edit: nil, enabled: true)
    let offset = source.length / 2 + 6
    source.insert("x", at: offset)
    let edit = LuauHighlighting.Edit(range: NSRange(location: offset, length: 1), delta: 1)
    let patch = cache.update(source, edit: edit, enabled: true)
    #expect(patch.range.length == line.utf16.count + 1)
    #expect(cache.starts.last == source.length)
    #expect(cache.starts.count == 10_001)
}

@Test @MainActor func textViewUpdatesSyntaxAndLineStartsAfterEdits() throws {
    _ = NSApplication.shared
    let editor = LuauTextView(frame: .zero)
    editor.configure()
    let layout = try #require(editor.layoutManager)
    editor.load("--[[\nreturn 1\n]]\nreturn 2")
    func color(_ offset: Int) -> NSColor? {
        layout.temporaryAttribute(.foregroundColor, atCharacterIndex: offset, effectiveRange: nil) as? NSColor
    }
    let keyword = try #require(color(17))
    #expect(color(5) != keyword)
    editor.insertText("x", replacementRange: NSRange(location: 3, length: 1))
    #expect(color(5) == keyword)
    editor.insertText("\n", replacementRange: NSRange(location: 0, length: 0))
    #expect(Array(editor.lineStarts) == [0, 1, 6, 15, 18])
    #expect(color(18) == keyword)
    editor.apply(EditorOptions(syntaxHighlighting: false))
    #expect(color(18) == nil)
    editor.apply(EditorOptions())
    #expect(color(18) == keyword)
}

// Run alone with ENSO_BENCHMARKS=1 swift test --filter benchmarkLuauEdits.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ENSO_BENCHMARKS"] == "1"))
func benchmarkLuauEdits() {
    let source = NSMutableString(string: String(repeating: "local count = math.floor(123) -- value\n", count: 10_000))
    let offset = 0
    var cache = LuauHighlighting()
    _ = cache.update(source, edit: nil, enabled: true)
    func measure(incremental: Bool, iterations: Int) -> Duration {
        var count = 0
        let elapsed = ContinuousClock().measure {
            for i in 0..<iterations {
                let range = NSRange(location: offset, length: i % 2)
                let replacement = range.length == 0 ? "x" : ""
                source.replaceCharacters(in: range, with: replacement)
                let edited = NSRange(location: offset, length: replacement.utf16.count)
                let edit = LuauHighlighting.Edit(range: edited, delta: edited.length - range.length)
                count += cache.update(source, edit: incremental ? edit : nil, enabled: true).tokens.count
            }
        }
        #expect(count > 0)
        return elapsed / iterations
    }
    let full = measure(incremental: false, iterations: 6)
    let incremental = measure(incremental: true, iterations: 200)
    print("BENCH 10,000 lines, offset 0, mean lexer and line index per edit, full \(full), incremental \(incremental)")
}

@Test func lineIndexMatchesRebuildAfterPastesAndUndo() {
    var seed: UInt64 = 731
    func pick(_ count: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1
        return Int(seed >> 32) % count
    }
    let source = NSMutableString(string: String(repeating: "local x = 😀\r\n--[[\ntext\n]]\n", count: 8))
    var cache = LuauHighlighting()
    _ = cache.update(source, edit: nil, enabled: true)
    func change(_ range: NSRange, to text: String) {
        source.replaceCharacters(in: range, with: text)
        let edited = NSRange(location: range.location, length: text.utf16.count)
        let edit = LuauHighlighting.Edit(range: edited, delta: edited.length - range.length)
        _ = cache.update(source, edit: edit, enabled: true)
        var full = LuauHighlighting()
        _ = full.update(source, edit: nil, enabled: true)
        #expect(Array(cache.starts) == Array(full.starts))
        #expect(cache.starts.indices.map(cache.starts.state) == full.starts.indices.map(full.starts.state))
    }
    let fragments = ["", "🌙", "\r", "\n", "\r\n", "--[[\n", "]]", "x\r\ny\n", "`{", "}`", "a"]
    for _ in 0..<500 {
        let offsets = (0...source.length).filter {
            $0 == source.length || !UTF16.isTrailSurrogate(source.character(at: $0))
        }
        let start = pick(offsets.count)
        let end = min(start + pick(6), offsets.count - 1)
        let range = NSRange(offsets[start]..<offsets[end])
        let original = source.substring(with: range)
        let paste = fragments[pick(fragments.count)]
        change(range, to: paste)
        if pick(3) == 0 {
            change(NSRange(location: range.location, length: paste.utf16.count), to: original)
        }
    }
}
