[Enso](../README.md) / User guide

# Using Enso

[Keyboard shortcuts](#keyboard-shortcuts) · [Editing](#editing-code) · [Find and replace](#find-and-replace) · [Library order](#library-order)

## Keyboard shortcuts

⌘ is Command, ⇧ is Shift, and ⌥ is Option. Only the wheel shortcut works globally. Use the other commands while working in Enso.

### Wheel

| Keys | Action |
| --- | --- |
| ⌘E | Show or hide the wheel with the default shortcut |
| Tab / ⇧Tab | Move forward or backward through available options |
| Return / Space | Choose the focused option |
| ⌘ + drag | Move a script |
| Esc | Cancel a drag, go from script actions back to the list, or dismiss the wheel |

To change the global shortcut, click the current combination next to **Settings → Shortcut & Startup → Toggle Enso**. Press a letter, number, or Space with Command, Option, or Control. You can include Shift. Press Esc to cancel recording.

### Files and windows

| Keys | Action |
| --- | --- |
| ⌘N / ⌘O | Start a new script or open an existing file |
| ⌘S / ⇧⌘S | Save or save a copy under a new name |
| ⌘, | Open Settings |
| ⌘W / ⌘M | Close the active window or minimize the editor |
| ⌘H / ⌘Q | Hide or quit Enso |

If you opened Settings from the wheel, closing Settings normally brings the home wheel back. Turn off **General → Return to wheel after closing Settings** to skip this step. If you opened Settings with **⌘,**, closing it won’t trigger a return to the wheel.

### Editor

| Keys | Action |
| --- | --- |
| ⌘Return | Execute the current editor contents. Choose whether to save pending edits first. |
| ⌘P | Go to a line or a line and column, such as `42:8` |
| ⌘F / ⌥⌘F | Toggle Find or its replacement field |
| ⌘G / ⇧⌘G | Go to the next or previous match |
| ⌘L | Select the current line or expand a selection to whole lines |
| ⌘/ | Toggle Luau comments on the current or selected lines |
| ⇧⌘D | Duplicate lines |
| ⌥↑ / ⌥↓ | Move lines up or down |
| ⇧⌘K | Delete lines |
| ⌘Z / ⇧⌘Z | Undo or redo |

## Editing code

To try two versions of a block, select its lines and press **⇧⌘D**. Select the version you want to set aside and press **⌘/** to comment it out. Press **⌘/** again to restore it.

In code, type an opening parenthesis, bracket, brace, quote, or backtick to insert a pair. Automatic pairing pauses inside comments and strings, with one exception for interpolation braces in backtick strings. With text selected, the pair wraps the selection. Type the closing character to step over it, or press Delete inside an empty pair to remove both characters.

Use **View** to toggle wrapping and line numbers. **Settings → Editor** also controls font, spacing, indentation, and syntax highlighting. With relative line numbers enabled, the current line shows its number and other lines show their distance from it.

## Find and replace

Select text and press **⌘F** to search for it. By default, Find ignores case and treats the query as plain text. Press **Return** or **⇧Return** in the field to step through matches. **Esc** returns to the editor.

| Option | When to use it |
| --- | --- |
| **Aa** | Match `Player` and skip `player`. |
| **Whole Word** | Match `count` and skip `counter` and `item_count`. |
| **Regex** | Match a pattern and reuse captured text in the replacement. |
| **In Selection** | Restrict changes to a selected block. Closing Find clears the restriction. |

### Rename numbered items in one block

1. Select the block and press **⌘F**. Turn on **In Selection** and **Regex** and turn off **Whole Word**.
2. Replace the query with `item(\d+)`. Press **⌥⌘F** to show the replacement field.
3. Enter `slot_$1`. The first captured group supplies the digits, so `item42` becomes `slot_42`.
4. Choose **Replace** for one match or **All** for every match in the block. An empty replacement deletes the matched text.

Use **↑** and **↓** in Find to browse recent searches. Move past the newest entry to restore your unfinished query. Quitting Enso clears the history. Closing Find clears **In Selection** but leaves **Aa**, **Whole Word**, and **Regex** as you set them.

## Library order

The wheel shows up to six files per page. Hold **⌘** and drag a file to a new slot. To cross a page boundary, pause over the previous or next arrow for half a second. Release on the arrow after the page changes or continue to a specific slot. Press **Esc** to cancel.

Once you arrange files, editing one keeps its position. New files follow the ones you arranged. See [Manage your library](../README.md#manage-your-library) for importing, renaming, and deleting files.
