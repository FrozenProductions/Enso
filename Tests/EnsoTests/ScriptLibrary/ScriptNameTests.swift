import Testing

@testable import Enso

@Test func scriptNameNormalizesOneExtension() throws {
    #expect(try ScriptName(" \tMoon  .LuAu \n").filename == "Moon.luau")
    #expect(try ScriptName("Moon.luau.luau").filename == "Moon.luau.luau")
    #expect(try ScriptName(" Moon.v2 ").filename == "Moon.v2.luau")
    for invalid in [" .LUAU ", "a\tb", "a\nb", "a\u{0}b", "a\u{7f}b"] {
        #expect(throws: ScriptStore.Failure.invalidName) { try ScriptName(invalid) }
    }
}

@Test func caseOnlyRenameExcludesOnlyCurrentSpelling() throws {
    let name = try ScriptName("moon")
    let current = "Moon.luau"
    #expect(!ScriptName.Occupied([current], excluding: current).contains(name))
    #expect(ScriptName.Occupied([current, "MOON.LUAU"], excluding: current).contains(name))
}
