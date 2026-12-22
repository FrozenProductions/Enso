import Foundation

/// Construct the live services only after importing legacy defaults at launch.
@MainActor
struct AppEnvironment {
    static let live = AppEnvironment()
    let defaults: UserDefaults
    let preferences: Preferences
    let editorPreferences: EditorPreferences
    let shortcuts: ShortcutStore
    let library: ScriptLibrary
    let executor: Executor
    let updater: AppUpdater
    let prompts: UserPrompts

    init(defaults: UserDefaults = .standard, store: ScriptStore? = nil, shortcuts: ShortcutStore? = nil,
         executor: Executor = Executor(), prompts: UserPrompts = UserPrompts()) {
        self.defaults = defaults
        preferences = Preferences(defaults: defaults)
        editorPreferences = EditorPreferences(defaults: defaults)
        self.shortcuts = shortcuts ?? ShortcutStore(defaults: defaults)
        library = ScriptLibrary(store: store ?? ScriptStore(orderDefaults: defaults))
        self.executor = executor
        updater = AppUpdater()
        self.prompts = prompts
    }
}
