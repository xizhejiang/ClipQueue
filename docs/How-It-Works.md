# How It Works

Everything lives in [`main.swift`](https://github.com/xizhejiang/ClipQueue/blob/main/main.swift)
(~400 lines): a `Store` class, a `Picker` (fuzzy search panel), an `AppDelegate`,
and a 6-line entry point.

## Components

```
Timer (0.5 s) ──▶ pollClipboard() ──▶ Store.touch(text) ──▶ history.json
                                          ▲
⌘⇧V (Carbon hotkey) ──▶ Picker.show() ──▶ select(text:) ──┘
   (📋 menu / Search… also opens it)          │
                                              ▼
                                  NSPasteboard.setString
                                              │  (+0.15 s delay)
                                              ▼
                                  CGEvent synthetic ⌘V ──▶ frontmost app
```

## Store — persistent LRU

- Plain `[String]`, index 0 = most recently used.
- `touch(text)` removes any existing equal entry, inserts at the front, trims
  the tail past 100, and saves.
- Persistence: JSON array at
  `~/Library/Application Support/ClipQueue/history.json`, written atomically
  on every change and loaded at launch. No database, no dependencies.

## Clipboard watcher

- A `Timer` polls `NSPasteboard.general.changeCount` every 0.5 s — the count
  changes on every clipboard write, so no polling of contents is needed when
  nothing changed.
- Skips content carrying the community-convention pasteboard types
  `org.nspasteboard.ConcealedType` / `TransientType` (used by password managers).
- After ClipQueue itself writes to the pasteboard it updates `lastChangeCount`
  so its own write is not re-recorded.

## Global hotkey

- Carbon `RegisterEventHotKey(⌘⇧V)` with an `InstallEventHandler` callback.
- This API needs **no** Accessibility/Input-Monitoring permission — the
  permission is only needed for the synthetic paste, not the hotkey.
- Side effect: while ClipQueue runs, ⌘⇧V no longer triggers the system
  “Paste and Match Style”. To rebind, edit the `RegisterEventHotKey(...)` call
  (virtual key + modifier flags) and rebuild.

## Fuzzy search panel (⌘⇧V)

- `Picker` owns a `KeyablePanel` — an `NSPanel` subclass with
  `canBecomeKey = true` and the `.nonactivatingPanel` style: it receives
  keystrokes **without activating ClipQueue**, so the app you were using stays
  frontmost and the synthetic ⌘V lands there.
- Layout: search `NSTextField` on top, single-column `NSTableView` in a scroll
  view, a shortcut hint at the bottom. Pops up near the mouse, clamped to the
  screen's `visibleFrame`; `level = .popUpMenu` floats above other windows.
- Arrow keys / ↵ / Esc are intercepted in the search field's delegate
  `control(_:textView:doCommandBy:)` (`moveUp`, `moveDown`, `insertNewline`,
  `cancelOperation`). Single-click on a row picks it via the table's action.
- `windowDidResignKey` closes the panel when you click elsewhere.

### Fuzzy matching

`Picker.fuzzyScore(query, text)` — case-insensitive **subsequence** match:
every query character must appear in the text in order, gaps allowed
(`gml` → `gmail.com`). Scoring per matched character:

- base 10 points, plus a growing streak bonus (5 × run length) for consecutive
  matches,
- +15 for a match at the start of the text or right after a space/newline/tab.

Results sort by score descending; ties keep LRU order. Empty query = full
history. With ≤100 items the scan runs on every keystroke with no debounce.

## Menu-bar menu

- The 📋 status item still uses a classic `NSMenu.popUp` at the mouse with the
  full history: numbered titles, newlines → `⏎`, truncated at 80 chars,
  tooltip shows the first 2000 chars — plus Search…, Clear History, Quit.

## Auto-paste

- After selection, waits 0.15 s so the menu closes and focus returns to the
  previous app, then posts a key-down/key-up pair for ⌘V via
  `CGEvent.post(tap: .cghidEventTap)`.
- `AXIsProcessTrusted()` gates this; if untrusted, it calls
  `AXIsProcessTrustedWithOptions` with the prompt option to trigger the system
  dialog, and the clip stays on the clipboard for a manual ⌘V.

## App lifecycle

- `NSApplication` with `.accessory` activation policy + `LSUIElement` in
  Info.plist: menu-bar only, no Dock icon, no app menu.
- Ad-hoc code signature (`codesign --sign -`) gives a stable identity so the
  Accessibility grant isn't lost on every rebuild.