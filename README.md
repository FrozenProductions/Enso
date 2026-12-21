<p align="center">
  <img src="Resources/Icons/AppIcon.png" alt="Enso icon" width="128" height="128">
</p>

<h1 align="center">Enso</h1>

Enso is a native macOS radial launcher and Luau editor for Roblox. Press **⌘E** to bring up the wheel, open Roblox, or jump straight into your local script library.

---

## Install

The prebuilt app runs on Apple silicon Macs with macOS 14 or newer.

1. Download [Enso-macOS-arm64.zip](https://github.com/FrozenProductions/Enso/releases/latest/download/Enso-macOS-arm64.zip) from the [latest release](https://github.com/FrozenProductions/Enso/releases/latest).
2. Unzip the archive and drag `Enso.app` into **Applications**.
3. Open **Enso** to choose your shortcut and practice using the wheel.

The optional tour shows how to select **Scripts → Create Script** and edit a sample greeting. Saving creates a real `.luau` file in your library. Finishing the tour opens the main wheel. Choose **Scripts → View Scripts** to find your file. You can replay the tour from **Help → Welcome to Enso…** while Settings or the editor is open.

The app is ad hoc signed and hasn’t been notarized by Apple. macOS may block it on first launch.

## Updates

Open **Settings → About** to check for updates or read the changelog without leaving Enso. Enso checks automatically by default and shows release notes when an update is available. Enable **Automatically install updates** to let Sparkle download updates in the background and install them when you quit.

If your copy predates the updater, install the first update-enabled release manually. Debug builds skip the updater.

## Using the wheel

After the tour, the wheel opens on launch by default. Click a section to select it, or use the keyboard. Enso keeps running in the background when you dismiss the wheel. It appears in the Dock and the **⌘Tab** app switcher while Settings or the editor is open, including when minimized.

| Shortcut | Action |
| --- | --- |
| ⌘E | Show or hide the wheel |
| ⌘, | Open Settings |
| ⌘N / ⌘O | Start a new script or open a .luau file |
| ⌘H / ⌘Q | Hide or quit Enso |
| Tab / ⇧Tab | Move to the next or previous item |
| Return / Space | Select the focused item |
| ⌘ + drag | Reorder scripts within a page or move them between pages |
| Esc | Cancel a drag, return from script actions to the library, or dismiss the wheel |
| ⌘P | Go to a line or line:column (for example, 42:8) |
| ⌘F | Toggle Find in the editor |
| ⌥⌘F | Toggle the replacement field in Find |
| ⌘G / ⇧⌘G | Jump to the next or previous match |
| ⌘/ | Toggle Luau comments on the current or selected lines |
| ⇧⌘D | Duplicate lines |
| ⌥↑ / ⌥↓ | Move lines up or down |
| ⇧⌘K | Delete lines |
| ⌘L | Select the current line or expand the selection to whole lines |
| ⌘S | Save the current script in the editor |
| ⇧⌘S | Save a copy under a new name |
| ⌘W | Close the active window |

In **Settings → General**, you can change the shortcut, position the wheel at your cursor, or set **Open wheel to → Script list** to skip the home screen.

Turn on **Settings → General → Start hidden** to launch Enso in the background, including at login. Press your wheel shortcut or open Enso again to show the wheel.

Closing Settings returns you to the home wheel by default. To stay in your previous app, turn off **Settings → General → Return to wheel after closing Settings**.

## Script library

Choose **Scripts → Create Script** to start writing. The editor supports Luau syntax highlighting, automatic indentation, line wrapping, and relative line numbers.

The editor automatically closes parentheses, brackets, braces, quotes, and backticks. Type an opening character to wrap selected text, type the closing character to skip over it, or press Delete inside an empty pair to remove both characters.

Press **⌘S** to name and save your script. You’ll find it under **Scripts → View Scripts**, with the most recently modified files first by default. Select a script to open it, execute it, or move it to the Trash.

The editor closes by default after you press **⌘S** or click **Save**. To keep editing, turn off **Settings → Editor → Close editor after saving**.

**File → Open…** starts in your library. If you choose a `.luau` file elsewhere, Save updates that file in place. **Save a Copy…** creates a sibling file and switches the editor to the copy. New scripts use the library.

To add existing `.luau` files to the wheel, choose **Settings → About → Show in Finder** and drop them into the folder that opens.

```text
~/Library/Application Support/Enso/Scripts/
```

> [!IMPORTANT]
> **Execute** sends the last saved version of the script. Save your changes first. You can write and manage scripts without an executor.

### Find and replace

Press **⌘F** to open Find beneath the filename. Select text first to fill in the Find field. By default, Find treats the query as literal text and ignores case. Press **Return** for the next match or **⇧Return** for the previous one. Press **⌘F** again or **Esc** to return to the code.

In the Find field, use **↑** and **↓** to browse earlier searches from this session. Press **↓** past the newest search to restore what you were typing. Quitting Enso clears the history.

- **Aa** turns on case-sensitive matching.
- **Whole Word** matches complete words. For example, `count` skips `counter` and `item_count`.
- **Regex** enables regular expressions. Use `$1`, `$2`, and so on in the replacement to reuse captured groups. For example, find `item(\d+)` and replace with `slot_$1` to change `item42` to `slot_42`.
- **In Selection** limits Find and Replace to the selected code. Select the code, turn on **In Selection**, then enter your query. Closing Find clears this limit.

Click the chevron or press **⌥⌘F** to show or hide the replacement field. Choose **Replace** to change the current match or **All** to change every match. Leave the replacement empty to delete matches.

### Reorder scripts

Hold **⌘** and drag a script to a new position. To move it to the previous or next page, hover over the corresponding arrow for half a second. Once the page changes, release on the arrow or keep dragging to a specific slot. Press **Esc** to cancel.

Enso remembers your custom order and adds new scripts after the ones you’ve arranged.

## Build from source

See the [source map](ORGANIZATION.md) to find each feature and its tests.

You’ll need macOS 14 or newer and Xcode Command Line Tools with Swift 6.2 or newer.

```bash
git clone https://github.com/FrozenProductions/Enso.git
cd Enso
make run
```

`make run` builds and opens `Enso.app`. Use `make build` to create the app bundle without launching it.

Run `make run ONBOARDING=1` to build in debug mode and show the welcome tour even if you’ve already completed it.

## Tests

```bash
swift test
```

To include the window and keyboard focus tests, run `ENSO_WINDOW_TESTS=1 swift test --no-parallel` in a graphical macOS session.

## CI and releases

When a branch push changes any `.swift` file, GitHub Actions runs the non-graphical tests for each commit in that push. Other branch pushes skip CI.

Push a new stable version tag such as `v1.1` or `v1.1.1` to test and release the tagged commit. Use an increasing version. CI uses the numeric version for both bundle version fields. To write the changelog, commit `ReleaseNotes/<tag>.md` (for example, `ReleaseNotes/v1.1.md`) before tagging. Otherwise CI generates notes from GitHub. The same notes appear in the GitHub Release and the signed Sparkle feed.

CI publishes `Enso-macOS-arm64.zip` and `appcast.xml` together. Enso reads the feed from the latest GitHub Release. Editing release text on GitHub later does not change the signed feed.

The Actions secret `SPARKLE_PRIVATE_KEY` must match `SUPublicEDKey` in `Resources/Info.plist`. The original key is stored under the Sparkle account `FrozenProductions.Enso` in the signing Mac’s login Keychain. Keep a secure backup and restrict who can push release tags.

## License

MIT License. See [LICENSE](LICENSE).
