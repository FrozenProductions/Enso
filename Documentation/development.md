[Documentation](README.md) / Development

# Local development

Use Xcode 26 or newer with Swift 6.2 or newer, the macOS 26 SDK or newer, Git, and Make. The app’s deployment target is macOS 14. The [Settings UI](../Sources/Enso/Settings/SettingsView.swift) references macOS 26 APIs behind availability checks. [Package.swift](../Package.swift) declares tools version 6.0, but the pinned SwiftUI Introspect dependency needs 6.2. The first build downloads dependencies.

```sh
swift --version
git clone https://github.com/FrozenProductions/Enso.git
cd Enso
make build
```

[Makefile](../Makefile) builds a release executable, assembles `Enso.app` in the repository root, and ad hoc signs it. The bundle includes the [Info.plist](../Resources/Info.plist), the icon compiled from [AppIcon.icon](../Resources/Icons/AppIcon.icon) by `actool`, Sparkle framework, and dependency licenses. Use the bundle to test app identity, icons, menus, and updates.

> Save any open work before running a local copy. `make run` passes `--replace-running`, which asks existing Enso and legacy Orbit instances to quit. Local bundles share the installed app’s preferences and script directory. Use disposable scripts for manual checks.

| Command | Result |
| --- | --- |
| `make run` | Build and open the release bundle. |
| `make run CONFIGURATION=debug` | Run with debug behavior, including a disabled updater. |
| `make run ONBOARDING=1` | Run a debug build with the welcome tour forced for this launch. |
| `make build SWIFT_FLAGS=--force-resolved-versions` | Build with CI’s dependency resolution policy, without opening the app. |

Finishing or skipping the tour opens the home wheel. On subsequent launches, **Start hidden** and **Open wheel to** control startup. Debug and release builds [track tour completion separately](../Sources/Enso/App/Welcome/WelcomeWindow.swift). If the shortcut fails to register, check for another running copy or a pending save prompt before retrying.

## Testing

From the repository root, run the same checks as [CI](../.github/workflows/ci.yml).

```sh
swift test --force-resolved-versions --no-parallel
```

AppKit focus and delayed search updates share the main run loop. Keep the suite serial for reproducible results. For a quick iteration, filter by a Swift Testing function name.

```sh
swift test --filter customOrderSurvivesEditsAndRename
```

To check Carbon event routing in a logged-in macOS session, run the opt-in test below. It sends synthetic press and release events to the test application without registering a global shortcut.

```sh
ENSO_TEST_CARBON=1 swift test --no-parallel --filter carbonRoutesHotKeyEventsToTheirOwner
```

The window handoff tests bring real windows to the front and temporarily change the test app’s activation policy. Run these in an interactive macOS session. They use temporary scripts and scripted save decisions.

```sh
ENSO_TEST_WINDOWS=1 swift test --no-parallel --filter WindowHandoffTests
```

### Writing tests

Use Swift Testing with `@testable import Enso`. Follow the [source map](architecture.md#source-map) to the closest existing test. Use `@MainActor` when exercising AppKit or main-actor state.

- [TestSupport.swift](../Tests/EnsoTests/TestSupport.swift) supplies temporary directories, stores, isolated defaults, and `waitUntil` for observable state changes. A temporary store still uses standard order defaults unless you inject a separate suite.
- [WheelTestSupport.swift](../Tests/EnsoTests/Wheel/WheelTestSupport.swift) creates virtual files for navigation and drag tests. Use a temporary directory when testing real membership or disk changes.
- [ExecutorTests.swift](../Tests/EnsoTests/API/ExecutorTests.swift) demonstrates request injection. Keep these tests independent of running local services.

### Manual checks by change

| Changed area | Check in the app |
| --- | --- |
| Wheel | With seven test files, drag across a page boundary. Cancel once with Esc, then commit and reopen the list to check persistence. |
| Editor | Save a draft, reopen it, edit it externally, then try saving local changes. Verify that saving a copy preserves both versions. |
| Focus and menus | Open a script from the wheel and type immediately after the animation. Check ⌘F, ⌘A in Find, ⌘G, ⇧⌘S, and ⌘W with Settings in front. |
| Settings | Open and close Settings twice from the wheel. Check that the wheel returns and accepts clicks. Repeat with return disabled. With the wheel already open, closing Settings should keep its page. |
| Motion and haptics | With haptics enabled, move across sectors. Check for one tick per crossing and none over disabled arrows. Try again with Reduce Motion enabled. |
| Windows | Open the editor, choose **Enso → Settings…**, then minimize the editor. Close Settings. The Dock icon should remain until you restore and close the editor. |
| Search | Search within a selection, edit the text, then close and reopen Find. Check that the old selection limit is gone. |

## Build problems

- **SwiftPM reports an unsupported tools version.** Compare `swift --version` and `xcode-select -p` with the toolchain you intended to use.
- **Resolution fails with locked versions.** Check [Package.resolved](../Package.resolved) against the manifest. Luminare tracks a branch, so an intentional dependency update should include review of the resolved revision.
- **Sparkle or a license is missing.** Build from the repository root with Make. Its copy steps expect SwiftPM’s default `.build` layout. If changing dependencies, check both the license loop and [About credits](../Sources/Enso/Settings/About/AboutView.swift).
