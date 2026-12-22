[Documentation](README.md) / Architecture

# How Enso works

Enso uses AppKit for the application loop, windows, events, and text editing. SwiftUI draws the wheel and editor controls. Settings uses Luminare. Start with the event that triggered the behavior, then follow it to the code that owns the state.

## Launch and windows

[EnsoApp](../Sources/Enso/App/EnsoApp.swift) imports legacy defaults before constructing the delegate and [AppEnvironment](../Sources/Enso/App/AppEnvironment.swift). One environment supplies the settings, shortcut store, script library, executor, updater and prompts. [EnsoDelegate](../Sources/Enso/App/EnsoDelegate.swift) applies the theme, starts the updater and installs the global shortcut handler. Onboarding takes precedence over **Start hidden**.

[WindowCoordinator](../Sources/Enso/App/Windowing/WindowCoordinator.swift) owns the wheel and regular window controllers. [UserPrompts](../Sources/Enso/App/Windowing/UserPrompts.swift) provides the file picker, save decisions and error presentation. Visible editors use sheets. Wheel actions, launch alerts and windows that cannot host a sheet retain modal prompts. Tests can supply decisions without showing dialogs.

[EnsoWindow](../Sources/Enso/App/Windowing/EnsoWindow.swift) tracks the editor, Settings, and welcome window in a weak collection. Presenting one switches the app to regular activation. Hiding or minimizing it keeps the presentation alive. Closing the last one returns Enso to accessory mode. The floating wheel and animation panels stay outside this collection.

Closing the last window leaves the shortcut active. Quit checks for unsaved work in the tour and editor before shutting down the shortcut handler. If Dock presence looks wrong, trace `prepareForPresentation()` and `close()` first.

### Returning to the wheel

[WheelPresentation](../Sources/Enso/App/Windowing/WheelPresentation.swift) coordinates editor morphs and delayed returns. Its state controls dismissal on focus loss. A new presentation cancels any pending return. Each dismissal has an identifier so an older animation completion cannot hide a resumed wheel.

- Settings opened from the wheel requests a return if `returnAfterSettings` is enabled at close. Presenting Settings from the menu clears the return request.
- Finishing the tour or returning from Settings preserves a visible wheel’s page and position. A fresh return opens Home after the last regular window has relinquished activation.
- Opening the editor from the wheel captures the Scripts page, selection and keyboard focus. Closing restores that destination even if another wheel was shown during editing. A fresh File menu editor has no return destination. Trashing the open script clears the destination.

Quit checks each workspace and rechecks edit revisions before replying. An edit in a previously confirmed window cancels termination.

## From a shortcut to a script

1. [ShortcutStore](../Sources/Enso/Shortcuts/ShortcutStore.swift) registers the shortcut. [ShortcutActivation](../Sources/Enso/Shortcuts/ShortcutActivation.swift) ignores repeats and releases, handles recording, and suppresses toggles during blocked states.
2. The delegate routes the toggle to the active tour or [WheelPanel](../Sources/Enso/Wheel/WheelPanel.swift). [WheelInput](../Sources/Enso/Wheel/WheelInput.swift) classifies key events and tracks a press through release. The tour shares the wheel keyboard commands. [WheelView](../Sources/Enso/Wheel/WheelView.swift) draws the current state.
3. [WheelNavigation](../Sources/Enso/Wheel/WheelOption.swift) tracks the screen, files, focus, and drag preview. Home skips library I/O. Starting at the script list offers **Create Script** when empty and falls back to Home if loading throws.
4. Picking a file opens its action screen. The delegate handles **Open**, **Execute**, and **Delete**. Open hands the file to the editor. Delete checks for unsaved edits before and after confirmation, then refreshes the list. See [file safeguards](storage.md#file-safeguards).

### Changing a wheel option

Start with `WheelScreen.sectors` in [WheelOption.swift](../Sources/Enso/Wheel/WheelOption.swift). Sector order also supplies the keyboard controls after filtering disabled options. [WheelGeometry](../Sources/Enso/Wheel/WheelGeometry.swift) maps a point to a sector using a top-left origin. Check pointer hits, Tab order, and the accessibility label in WheelView together.

For a new action, trace `WheelNavigation.select` through the panel to the delegate. Keep page and focus changes in navigation. During a drag, [ScriptReorder](../Sources/Enso/Wheel/ScriptReorder.swift) previews changes in memory. Cancellation restores the original files and page. A changed, committed order is saved once.

## Editor commands and text

[AppMenu](../Sources/Enso/App/AppMenu.swift) sends New and Open to the delegate. Save and Find menu actions use the responder chain. [EditorCommand](../Sources/Enso/Editor/Window/EditorCommand.swift) maps menu selectors and key events to commands. ScriptWindow checks availability for menu validation and dispatch. Only a focused, editable text view without marked text handles line commands. For a shortcut that works in the text view but fails in a search field, check [ScriptWindow](../Sources/Enso/Editor/Window/ScriptWindow.swift) and the current first responder.

[EditorWindow](../Sources/Enso/Editor/Window/EditorWindow.swift) manages the editor window and asks WheelPresentation to handle the transition. [ScriptWorkspace](../Sources/Enso/Editor/ScriptWorkspace.swift) owns the draft, original text, naming state, and save decisions. [EditorCard](../Sources/Enso/Editor/Window/EditorCard.swift) lays out the controls around the native text view.

Text edits update the draft’s dirty state. With Find open and a nonempty query, [EditorSearch](../Sources/Enso/Editor/FindAndNavigate/EditorSearch.swift) cancels any pending refresh and schedules a new one after 100 ms. [LuauHighlighting](../Sources/Enso/Editor/TextSystem/LuauHighlighting.swift) caches line starts and lexer state to resume work after an edit. AppKit ranges use UTF-16 offsets. [GoToLine](../Sources/Enso/Editor/FindAndNavigate/GoToLine.swift) accepts one-based character columns and converts them to a caret offset. Test changes with emoji, multiline strings, and edits near line boundaries.

## Local executor

[WheelView](../Sources/Enso/Wheel/WheelView.swift) starts [Executor](../Sources/Enso/API/Executor.swift) monitoring when the interactive wheel appears. The monitor waits two seconds between refreshes. Concurrent refreshes share a discovery task. The indicator reflects a reachable local listener. It cannot confirm the listener’s identity or whether a script completed.

Execute revalidates the file and reads its saved contents. Executor rejects empty input and overlapping sends, refreshes the connection, and clears the cached port on send failure. [ExecutorSocket](../Sources/Enso/API/ExecutorSocket.swift) handles loopback I/O. Use the injected request closure to simulate failures in tests.

## Source map

Each row links a change to its implementation and related tests. For temporary stores, defaults, and wheel fixtures, see [Writing tests](development.md#writing-tests).

| Change | Source | Tests |
| --- | --- | --- |
| Welcome tour and key display | [Welcome](../Sources/Enso/App/Welcome/) | [WelcomeTests](../Tests/EnsoTests/App/WelcomeTests.swift) |
| Shortcut activation and registration | [ShortcutActivation](../Sources/Enso/Shortcuts/ShortcutActivation.swift), [ShortcutStore](../Sources/Enso/Shortcuts/ShortcutStore.swift), [ShortcutRegistrar](../Sources/Enso/Shortcuts/ShortcutRegistrar.swift), [Shortcut](../Sources/Enso/Shortcuts/Shortcut.swift) | [ShortcutActivationTests](../Tests/EnsoTests/Shortcuts/ShortcutActivationTests.swift), [ShortcutStoreTests](../Tests/EnsoTests/Shortcuts/ShortcutStoreTests.swift), [CarbonShortcutTests](../Tests/EnsoTests/Shortcuts/CarbonShortcutTests.swift) |
| Window returns and quit | [WindowCoordinator](../Sources/Enso/App/Windowing/WindowCoordinator.swift), [WheelPresentation](../Sources/Enso/App/Windowing/WheelPresentation.swift) | [WindowCoordinatorTests](../Tests/EnsoTests/App/WindowCoordinatorTests.swift), [WindowHandoffTests](../Tests/EnsoTests/App/WindowHandoffTests.swift) |
| Dock presence and title-bar dragging | [Windowing](../Sources/Enso/App/Windowing/), [SettingsWindow](../Sources/Enso/Settings/SettingsWindow.swift), [ScriptWindow](../Sources/Enso/Editor/Window/ScriptWindow.swift) | [Manual checks](development.md#manual-checks-by-change), [SettingsWindowTests](../Tests/EnsoTests/Settings/SettingsWindowTests.swift) |
| Menu commands and keyboard focus | [AppMenu](../Sources/Enso/App/AppMenu.swift), [ScriptWindow](../Sources/Enso/Editor/Window/ScriptWindow.swift) | [EditorCommandTests](../Tests/EnsoTests/Editor/Window/EditorCommandTests.swift), [AppMenuTests](../Tests/EnsoTests/App/AppMenuTests.swift), [Manual checks](development.md#manual-checks-by-change) |
| Wheel hit-testing and selection | [WheelGeometry](../Sources/Enso/Wheel/WheelGeometry.swift), [WheelOption](../Sources/Enso/Wheel/WheelOption.swift) | [WheelInputTests](../Tests/EnsoTests/Wheel/WheelInputTests.swift), [WheelGeometryTests](../Tests/EnsoTests/Wheel/WheelGeometryTests.swift), [WheelNavigationTests](../Tests/EnsoTests/Wheel/WheelNavigationTests.swift) |
| Dragging across pages | [WheelPanel](../Sources/Enso/Wheel/WheelPanel.swift), [ScriptReorder](../Sources/Enso/Wheel/ScriptReorder.swift) | [ScriptReorderTests](../Tests/EnsoTests/Wheel/ScriptReorderTests.swift) |
| Wheel animation and haptics | [WheelEntrance](../Sources/Enso/Wheel/WheelEntrance.swift), [WheelPanel](../Sources/Enso/Wheel/WheelPanel.swift) | [WheelEntranceTests](../Tests/EnsoTests/Wheel/WheelEntranceTests.swift), [Manual checks](development.md#manual-checks-by-change) |
| Open, save, rename, or discard a draft | [ScriptWorkspace](../Sources/Enso/Editor/ScriptWorkspace.swift), [EditorWindow](../Sources/Enso/Editor/Window/EditorWindow.swift) | [ScriptWorkspaceTests](../Tests/EnsoTests/Editor/ScriptWorkspaceTests.swift), [EditorSaveTests](../Tests/EnsoTests/Editor/Window/EditorSaveTests.swift) |
| Find, replace, and go to line | [FindAndNavigate](../Sources/Enso/Editor/FindAndNavigate/) | [FindAndNavigate](../Tests/EnsoTests/Editor/FindAndNavigate/) |
| Editor layout, ruler, and highlighting | [EditorCard](../Sources/Enso/Editor/Window/EditorCard.swift), [EditorScrollView](../Sources/Enso/Editor/TextSystem/EditorScrollView.swift) | [TextSystem](../Tests/EnsoTests/Editor/TextSystem/) |
| Typing and line commands | [LuauTextView](../Sources/Enso/Editor/TextSystem/LuauTextView.swift), [LineCommands](../Sources/Enso/Editor/TextSystem/LineCommands.swift) | [DelimiterPairsTests](../Tests/EnsoTests/Editor/TextSystem/DelimiterPairsTests.swift), [LineCommandsTests](../Tests/EnsoTests/Editor/TextSystem/LineCommandsTests.swift) |
| File operations and library order | [ScriptStore](../Sources/Enso/ScriptLibrary/ScriptStore.swift) | [ScriptStoreTests](../Tests/EnsoTests/ScriptLibrary/ScriptStoreTests.swift) |
| Settings window and pane resets | [SettingsActions](../Sources/Enso/Settings/SettingsActions.swift), [SettingsView](../Sources/Enso/Settings/SettingsView.swift), [Preferences](../Sources/Enso/Preferences/Preferences.swift) | [SettingsActionsTests](../Tests/EnsoTests/Settings/SettingsActionsTests.swift), [SettingsWindowTests](../Tests/EnsoTests/Settings/SettingsWindowTests.swift), [PreferencesTests](../Tests/EnsoTests/Preferences/PreferencesTests.swift) |
| Editor settings | [EditorSettingsView](../Sources/Enso/Settings/EditorSettingsView.swift) | [EditorSettingsTests](../Tests/EnsoTests/Editor/TextSystem/EditorSettingsTests.swift) |
| About and changelog | [About](../Sources/Enso/Settings/About/) | [ChangelogTests](../Tests/EnsoTests/Settings/ChangelogTests.swift) |
| Defaults and migrations | [Preferences](../Sources/Enso/Preferences/) | [Preferences](../Tests/EnsoTests/Preferences/) |
| Executor status and errors | [API](../Sources/Enso/API/) | [ExecutorTests](../Tests/EnsoTests/API/ExecutorTests.swift) |

Keep controls used by one settings pane alongside that pane. Reusable glass and capsule styles live in [Shared](../Sources/Enso/Shared/).
