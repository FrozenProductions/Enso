[Documentation](README.md) / Storage

# Storage and compatibility

[ScriptStore](../Sources/Enso/ScriptLibrary/ScriptStore.swift) handles files in one directory. [ScriptWorkspace](../Sources/Enso/Editor/ScriptWorkspace.swift) tracks the active store, file URL, original text, and current draft. These distinctions matter when changing Save, Rename, or Open.

| Operation | Destination and effect |
| --- | --- |
| New | Starts an unsaved draft in the library at `~/Library/Application Support/Enso/Scripts/`. Choosing a name alone creates no file. |
| File → Open… | [EditorWindow](../Sources/Enso/Editor/Window/EditorWindow.swift) builds a store rooted at the selected file’s parent. The selected file must pass the same membership checks as a library entry. Saves use that directory until the workspace switches documents. |
| Save | Creates a UTF-8 file on first save. Subsequent saves check the original contents before updating the same path. |
| Save a Copy… | Writes the editor text to a new file in the active store and switches the workspace to that file. The original stays on disk. The usual close-after-save preference still applies. |
| Rename | Moves an existing file without overwriting a destination. Renaming alone can leave unsaved text in the editor. |
| Delete | Moves a confirmed library member to the system Trash and removes its saved position. |

## File safeguards

- **Listing and naming follow different rules.** Only visible regular files in the directory with the exact extension `.luau` appear. Every directory entry reserves its name, including symlinks, directories, and files with differently cased extensions. A file can therefore block a name without appearing on the wheel.
- **Validate names in the store.** `destination` trims whitespace, strips an optional trailing `.luau` suffix regardless of case, and rejects empty names, leading dots, slashes, colons, and control characters. Collision checks fold case. Creation uses `.withoutOverwriting` and rename uses `RENAME_EXCL` to catch a destination created after validation.
- **Treat wheel entries as snapshots.** `member` lists the directory again, compares standardized path bytes, and checks the file number when supplied. Replacing a file at the same path can invalidate a selection. Refresh the wheel before retrying.
- **Keep the draft until the next file is readable.** `openDocument` reads a different file before prompting about unsaved edits. If the prompt was necessary, it revalidates and reads again after confirmation.
- **Compare bytes on save.** An external edit can change Unicode normalization while leaving Swift strings equal. `update` compares the disk bytes to the original UTF-8 bytes before an atomic write. The check and write are separate operations. On a conflict, preserve the draft and offer Save a Copy.

Exercise changes in [ScriptStoreTests](../Tests/EnsoTests/ScriptLibrary/ScriptStoreTests.swift), [ScriptWorkspaceTests](../Tests/EnsoTests/Editor/ScriptWorkspaceTests.swift), and [EditorSaveTests](../Tests/EnsoTests/Editor/Window/EditorSaveTests.swift). Include a destination that disappears during confirmation and a file changed outside the editor.

## Library order

The defaults key is `scriptOrder.` followed by the standardized directory path. Its value is an array of filenames including extensions. Ranked entries come first. The remaining files sort by descending modification date, then by localized name. Rename replaces the stored filename and Trash removes it.

Copying a script directory backs up the files. To reproduce a custom order in a test, also supply `orderDefaults` for the test directory and use `saveOrder` to seed it.

## Preferences and upgrades

The bundle identifier is `frozenproductions.enso`. Debug and release builds share preferences, but [WelcomeWindow](../Sources/Enso/App/Welcome/WelcomeWindow.swift) uses `hasCompletedDebugWelcome` and `hasCompletedWelcome` respectively. [Launch at login](../Sources/Enso/Settings/General/LoginItemRow.swift) reads the system registration from `SMAppService.mainApp`. **Start hidden** is a separate app preference.

| Owner | How to change it |
| --- | --- |
| [Preferences](../Sources/Enso/Preferences/Preferences.swift) | Keep persisted names stable in [AppPreferenceKey](../Sources/Enso/Preferences/AppPreferenceKey.swift). Add the default and update the corresponding pane reset together. `Preferences(defaults:)` uses the supplied suite for every AppStorage property. |
| [EditorPreferences](../Sources/Enso/Preferences/EditorPreferences.swift) | The `editorOptions` key holds a property-list encoded `EditorOptions`. Support missing fields when decoding older data. Follow the optional backing fields for wrapping and close-after-save. |
| [ShortcutStore](../Sources/Enso/Shortcuts/ShortcutStore.swift) | The `orbitShortcut` key holds JSON-encoded shortcut data. Enso registers a replacement before unregistering the working shortcut. The default combination lives in [Shortcut.swift](../Sources/Enso/Shortcuts/Shortcut.swift). |
| [LegacyPreferences](../Sources/Enso/Preferences/LegacyPreferences.swift) | The one-time import from `local.newui.Orbit` copies allowed keys and script orders only when absent. Onboarding is excluded. |

The bundle ID changed from `local.newui.Orbit` to `frozenproductions.enso` in Enso 1.4. Highlight intensity, instant keyboard focus, the animation toggle, and saved Find flags were added later. Classify new settings in `AppPreferenceKey.wasStoredInOrbit` using that historical schema. Adding a key to the legacy allowlist won’t migrate users who already have `didMigrateOrbitPreferences` set. Test both a fresh domain and an existing one in [Preferences tests](../Tests/EnsoTests/Preferences/). For editor changes, decode an older payload and verify unrelated choices survive.
