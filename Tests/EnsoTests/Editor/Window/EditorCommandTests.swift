import AppKit
import Carbon.HIToolbox
import Testing

@testable import Enso

@Test func editorKeyRouting() {
    let cases: [(Int, String?, NSEvent.ModifierFlags, EditorCommand?)] = [
        (kVK_ANSI_F, "f", .command, .find),
        (kVK_ANSI_F, "f", [.command, .option], .replace),
        (kVK_ANSI_F, "F", [.command, .control], nil),
        (kVK_ANSI_P, "p", .command, .goToLine),
        (kVK_ANSI_G, "G", [.command, .shift], .previous),
        (kVK_ANSI_G, "g", .command, .next),
        (kVK_Escape, nil, [], .closePanel),
        (kVK_Return, nil, .shift, .previousFromField),
        (kVK_Return, nil, .command, .execute),
        (kVK_ANSI_KeypadEnter, nil, [.command, .numericPad], .execute),
        (kVK_UpArrow, nil, [.option, .function], .moveLine(up: true)),
        (kVK_DownArrow, nil, [.option, .shift], nil),
        (kVK_ANSI_D, "D", [.command, .shift], .duplicate),
        (kVK_ANSI_K, "K", [.command, .shift], .delete),
        (kVK_ANSI_Slash, "/", .command, .comment),
        (kVK_ANSI_L, "l", .command, .selectLine),
    ]
    for (code, key, flags, expected) in cases {
        #expect(EditorCommand.classify(code: UInt16(code), key: key, flags: flags) == expected)
    }
}

@Test @MainActor func scriptWindowUsesInjectedPreferencesAndExecution() async throws {
    _ = NSApplication.shared
    try await withTemporaryDefaults { defaults in
        var prompts = UserPrompts()
        prompts.execution = { _, _, needsName in
            #expect(needsName)
            return .skipSave
        }
        let environment = AppEnvironment(defaults: defaults, prompts: prompts)
        let controller = EditorWindow(wheel: WheelPanel(environment: environment))
        let window = controller.window
        defer { window.close() }
        var sent: [String] = []
        window.sendScript = { sent.append($0) }
        controller.workspace.editor.load("print(42)")
        let toggle = NSMenuItem(title: "", action: #selector(ScriptWindow.toggleWrapping(_:)), keyEquivalent: "")
        let initial = environment.editorPreferences.options.wrapLongLines
        window.toggleWrapping(nil)
        #expect(window.validateMenuItem(toggle))
        #expect(toggle.state == (initial ? .off : .on))
        let execute = NSMenuItem(title: "", action: #selector(ScriptWindow.executeScript(_:)), keyEquivalent: "")
        controller.workspace.beginNaming(.copy)
        #expect(!window.validateMenuItem(execute))
        window.executeScript(nil)
        controller.workspace.cancelNaming()
        #expect(window.validateMenuItem(execute))
        window.executeScript(nil)
        try await waitUntil { !sent.isEmpty }
        #expect(sent == ["print(42)"])
        withExtendedLifetime(controller) {}
    }
}
