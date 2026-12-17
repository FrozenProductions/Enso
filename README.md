<p align="center">
  <img src="Resources/Icons/AppIcon.png" alt="Enso icon" width="128" height="128">
</p>

<h1 align="center">Enso</h1>

Enso is a native macOS radial launcher and Luau editor for Roblox. Press **⌘E** to bring up the wheel, open Roblox, or jump straight into your local script library.

---

## Build

You’ll need macOS 14 or newer and Xcode Command Line Tools with Swift 6.2 or newer.

```bash
git clone https://github.com/FrozenProductions/Enso.git
cd Enso
make run
```

`make run` builds and opens `Enso.app`. Use `make build` to create the app bundle without launching it.

## Using the wheel

The wheel opens on launch. Click a section to select it, or use the keyboard. Enso keeps running in the background when you dismiss the wheel.

| Shortcut | Action |
| --- | --- |
| ⌘E | Show or hide the wheel |
| Tab / ⇧Tab | Move to the next or previous item |
| Return / Space | Select the focused item |
| Esc | Return from script actions to the library, or dismiss the wheel elsewhere |
| ⌘S | Save the current script in the editor |
| ⌘W | Close the editor window |

In **Settings → General**, you can change the shortcut, position the wheel at your cursor, or set **Open wheel to → Script list** to skip the home screen.

## Script library

Choose **Scripts → Create Script** to start writing. The editor supports Luau syntax highlighting, automatic indentation, line wrapping, and relative line numbers.

Press **⌘S** to name and save your script. You’ll find it under **Scripts → View Scripts**, with the most recently modified files first. Select a script to open it, execute it, or move it to the Trash.

To add existing `.luau` files, choose **Settings → About → Show in Finder** and drop them into the folder that opens.

```text
~/Library/Application Support/Enso/Scripts/
```

> [!IMPORTANT]
> **Execute** sends the last saved version of the script. Save your changes first. You can write and manage scripts without an executor.

## Tests

```bash
swift test
```

To include the window and keyboard focus tests, run `ENSO_WINDOW_TESTS=1 swift test --no-parallel` in a graphical macOS session.

## CI and releases

GitHub Actions runs the non-graphical tests for each commit in a branch push. Pushing a new tag of any name tests the tagged commit, then builds and publishes `Enso-macOS-arm64.zip` as a GitHub Release if the tests pass.

The archive contains an ad hoc signed Apple silicon build of `Enso.app`. It isn't notarized.

## License

MIT License. See [LICENSE](LICENSE).
