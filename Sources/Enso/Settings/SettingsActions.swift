import Foundation

@MainActor
struct SettingsActions {
    let preferences: Preferences
    let editor: EditorPreferences
    let shortcuts: ShortcutStore
    let disableLogin: () -> String?
    let resetUpdates: () -> Void

    func resetAll() -> String? {
        preferences.resetGeneral()
        preferences.resetAppearance()
        preferences.resetStartup()
        shortcuts.apply(.standard)
        let loginError = disableLogin()
        editor.reset()
        resetUpdates()
        let errors = [shortcuts.message, loginError].compactMap { $0 }
        return errors.isEmpty ? nil : errors.joined(separator: "\n")
    }
}
