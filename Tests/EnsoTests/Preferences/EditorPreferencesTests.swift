import Foundation
import Testing

@testable import Enso

@Test @MainActor func editorPreferencePersistenceAndReset() throws {
    try withTemporaryDefaults { defaults in
        defaults.set(0.42, forKey: "glassDimming")
        let preferences = EditorPreferences(defaults: defaults)
        #expect(preferences.options.closeAfterSaving)
        preferences.options.closeAfterSaving = false
        preferences.options.fontFamily = "Menlo"
        preferences.options.fontSize = 21
        preferences.options.relativeNumbers = true
        preferences.options.syntaxTheme = .colorblindFriendly
        preferences.options.cursorStyle = .block
        preferences.options.wrapLongLines = false
        let restored = EditorPreferences(defaults: defaults)
        #expect(restored.options == preferences.options)
        restored.reset()
        #expect(EditorPreferences(defaults: defaults).options == EditorOptions())
        #expect(defaults.double(forKey: "glassDimming") == 0.42)
    }
}

@Test @MainActor func legacyEditorPreferencesKeepTheirValuesAndEnableWrapping() throws {
    try withTemporaryDefaults { defaults in
        let oldOptions: [String: Any] = [
            "showLineNumbers": false, "relativeNumbers": true, "fontSize": 21.0,
            "lineSpacing": 6.0, "syntaxHighlighting": false, "tabWidth": 2.0,
            "insertSpaces": true, "autoIndent": false,
        ]
        defaults.set(
            try PropertyListSerialization.data(fromPropertyList: oldOptions, format: .binary, options: 0),
            forKey: "editorOptions")
        let options = EditorPreferences(defaults: defaults).options
        #expect(options == EditorOptions(
            showLineNumbers: false, relativeNumbers: true, fontSize: 21,
            lineSpacing: 6, syntaxHighlighting: false, tabWidth: 2, insertSpaces: true, autoIndent: false))
        #expect(options.syntaxTheme == .standard)
        #expect(options.cursorStyle == .line)
        #expect(options.wrapLongLines)
        #expect(options.closeAfterSaving)
    }
}

@Test @MainActor func sliderChangesStayInPreviewUntilFlushed() throws {
    try withTemporaryDefaults { defaults in
        let preferences = EditorPreferences(defaults: defaults)
        for spacing in 0...12 {
            preferences.options.lineSpacing = Double(spacing)
            #expect(preferences.options.lineSpacing == Double(spacing))
            #expect(preferences.documentOptions == EditorOptions())
            #expect(defaults.data(forKey: "editorOptions") == nil)
        }
        preferences.flush()
        #expect(preferences.documentOptions == preferences.options)
        #expect(EditorPreferences(defaults: defaults).options.lineSpacing == 12)
        preferences.options.tabWidth = 6
        preferences.reset()
        #expect(EditorPreferences(defaults: defaults).options == EditorOptions())
    }
}

@Test @MainActor func sliderDebounceCommitsTheLastValue() async throws {
    try await withTemporaryDefaults { defaults in
        let preferences = EditorPreferences(defaults: defaults)
        preferences.options.fontSize = 21
        preferences.options.fontSize = 23
        try await waitUntil { preferences.documentOptions.fontSize == 23 }
        #expect(EditorPreferences(defaults: defaults).options.fontSize == 23)
    }
}
