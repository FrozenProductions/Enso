<p align="center">
  <img src="Resources/Icons/AppIcon.png" alt="" width="144" height="144">
</p>

<h1 align="center">Enso</h1>

Enso is a radial launcher and Luau editor for macOS. Press **⌘E** (the default shortcut) from any app to open a wheel where you can launch Roblox, write a script, or pick one from your Mac.

**[Download Enso for Apple silicon](https://github.com/FrozenProductions/Enso/releases/latest/download/Enso-macOS-arm64.zip)** · macOS 14 or later · [Release notes](https://github.com/FrozenProductions/Enso/releases/latest)

[Install](#install) · [First script](#write-your-first-script) · [Library](#manage-your-library) · [Shortcuts](Documentation/guide.md#keyboard-shortcuts) · [Troubleshooting](#troubleshooting) · [Developer documentation](Documentation/README.md)

<p align="center">
  <img src="Resources/preview.webp" alt="The Enso home wheel with script and Roblox actions around a central button" width="500">
</p>

## Install

1. Unzip the download and drag **Enso.app** to **Applications**.
2. Open **Enso**. Keep **⌘E** or choose another shortcut.
3. Finish the tour or choose **Skip tour** to open the home wheel. If you save the sample script, it stays in your library.

Enso is ad hoc signed and hasn’t been notarized by Apple. macOS may block the first launch. To allow it:

1. In **Finder**, Control-click **Enso.app** and choose **Open**, then confirm **Open** in the dialog. You only need to do this once.
2. If macOS just says the app can’t be opened, open **System Settings → Privacy & Security**, scroll to the message about Enso, and choose **Open Anyway**.

If Enso still won’t open, the downloaded copy is probably quarantined. Remove the quarantine flag in Terminal and open the app again:

```sh
xattr -d com.apple.quarantine /Applications/Enso.app
```

Use your own path if you installed Enso somewhere else.

## Write your first script

1. On the home wheel, choose **Scripts → Create Script**. If the wheel is hidden, press your shortcut to show it.
2. Type `print("Hello, world!")` and press **⌘S**. Enter a name such as `Hello` and choose **Save**. To keep editing after this and future saves, uncheck **Close editor after saving** before you save.
3. By default, the editor closes and returns you to **Scripts**. Choose **View Scripts → Hello → Open** to edit your file again.

Until you quit, Enso remembers your cursor or selection and scroll position for the last 50 scripts you closed.

Prefer the keyboard? Use **Tab** or **⇧Tab** to move around the wheel and **Return** or **Space** to select. **Esc** backs out of a script’s actions or dismisses the wheel. Enso keeps listening for your shortcut until you choose **Quit**.

Press **⌘Return** in the editor to send the current code to the local executor. For new or edited scripts, choose **Save & Execute**, **Execute Without Saving**, or **Cancel**. The editor stays open and shows whether the send succeeded.

> **Execute** on the wheel sends the file on disk to a local listener. The green link icon shows that a connection is available. Enso can’t verify which app is listening or whether the script ran. Use only a local executor you trust. You can write, save, and organize scripts without an executor.

## Manage your library

Choose **Settings → About → Show in Finder** to open the library. Drop existing `.luau` files directly into this folder to add them to the wheel.

```text
~/Library/Application Support/Enso/Scripts/
```

- **Edit a file elsewhere** with **File → Open…** (⌘O). Save updates the original in place. **Save a Copy…** (⇧⌘S) creates a file beside it. If the editor stays open, you’ll be editing the copy.
- **Rename a script** by clicking its filename in the editor.
- **Switch pages** by clicking the previous or next arrow.
- **Reorder scripts** by holding **⌘** and dragging a script to a new slot. To move it to another page, pause over a page arrow for half a second while dragging. Newest edits appear first until you set a custom order.
- **Remove a script** by choosing **Delete → Move to Trash**. You can recover it from the Mac’s Trash.

## Make Enso yours

| I want to… | In Settings, choose… |
| --- | --- |
| Change colors or glass dimming | **Appearance → Theme**, **Accent color**, or **Glass dimming** |
| Change the global shortcut | **Shortcut & Startup → Toggle Enso** |
| Keep editing after saving | **Editor → Close editor after saving** and turn it off |
| Go straight to my files | **General → Open wheel to → Script list** |
| Show the wheel under the pointer | **General → Wheel position → Cursor** |
| Launch quietly at sign-in | **Shortcut & Startup** and enable both **Launch at login** and **Start hidden** |
| Check for updates or read release notes | **About → Check for Updates…** or **View Changelog** |

Each reset applies only to its pane. **Reset Update Settings** in **About** turns on automatic checks and turns off automatic installation.

Automatic update checks are on by default. To enable **Automatically install updates** in **About**, leave **Automatically check for updates** on.

[Read the user guide](Documentation/guide.md) for keyboard shortcuts, Find and Replace, and multiline editing.

## Troubleshooting

**Enso disappeared.** With only the wheel active, Enso stays out of the Dock and ⌘Tab. Press your shortcut or reopen Enso from Applications. To replay the tour, open Settings or the editor and choose **Help → Welcome to Enso…**.

**The shortcut is taken.** If the launch alert appears, quit any older copy of Enso and click **Retry**. During setup, choose **Change shortcut**. Later, use **Settings → Shortcut & Startup → Toggle Enso**.

**A script is missing.** Put the actual file directly in the library. Enso skips hidden files, symbolic links, subfolders, and extensions other than lowercase `.luau`. Reopen **View Scripts** to refresh the list.

**The file changed on disk.** Choose **Save a Copy…** with a different name to preserve your edits. Compare the two files before replacing either one.

**macOS won’t open Enso the first time.** Control-click **Enso.app** in Finder and choose **Open**, or allow it from **System Settings → Privacy & Security → Open Anyway**. If neither works, clear the quarantine flag with `xattr -d com.apple.quarantine /Applications/Enso.app` (use your own path if Enso lives elsewhere) and launch it again.

**Enso doesn’t launch at login.** In **Settings → Shortcut & Startup**, check for **Approve Enso in Login Items…**. If **Start hidden** is on, press your shortcut to show the wheel.

**Open Roblox fails.** Check that Roblox Player is installed. If it is, try opening it directly to see whether macOS reports a launch error.

## Development

[Build from source](Documentation/development.md) · [Architecture](Documentation/architecture.md) · [Storage](Documentation/storage.md) · [Release process](Documentation/releases.md) · [MIT license](LICENSE)

### Tests

Run `swift test --no-parallel` on macOS. See [testing](Documentation/development.md#testing) for the CI command and manual window checks.
