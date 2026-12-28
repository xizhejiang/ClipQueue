# ClipQueue

A minimal clipboard history manager for macOS — **a single Swift file, no dependencies**.

- 📋 Records every copied text, deduplicated, newest/most-used first.
- Keeps at most **100** entries — least-recently-used are evicted first (LRU).
- Persisted to `~/Library/Application Support/ClipQueue/history.json`.
- **⌘⇧V** (Cmd+Shift+V) pops up a menu at the mouse to pick a past clip.
  Selecting one copies it and auto-pastes into the current app.
- Also available via the 📋 menu-bar icon (Clear History / Quit there).
- Skips clipboard content marked private by password managers
  (`org.nspasteboard.ConcealedType` / `TransientType`).

## Requirements

- macOS 12 (Monterey) or later
- Xcode Command Line Tools (`xcode-select --install`) — no full Xcode needed

## Build & run

```sh
./build.sh          # compiles main.swift and assembles ClipQueue.app
open ClipQueue.app
```

The build ad-hoc-signs the app so the Accessibility permission survives rebuilds.

## Permissions

Auto-paste needs **Accessibility** permission (System Settings → Privacy &
Security → Accessibility → enable ClipQueue). The first selection triggers the
prompt; until granted, selecting just copies — press ⌘V yourself. If auto-paste
doesn't work right after granting, quit and reopen the app.

## Start at login

System Settings → General → Login Items → “+” → choose `ClipQueue.app`.

## How it works

| Piece | Implementation |
|---|---|
| Clipboard watch | Polls `NSPasteboard.general.changeCount` every 0.5 s |
| History store | In-memory `[String]` in LRU order, saved as JSON (atomic write) |
| Global hotkey | Carbon `RegisterEventHotKey` (⌘⇧V), no event tap needed |
| Popup | `NSMenu.popUp` at the mouse location |
| Auto-paste | Synthetic ⌘V via `CGEvent` (requires Accessibility) |
| UI | Menu-bar only (`LSUIElement`), no Dock icon |

More details in the [Wiki](https://github.com/xizhejiang/ClipQueue/wiki).

## Notes & limitations

- ⌘⇧V overrides “Paste and Match Style” system-wide while ClipQueue runs.
  To change the hotkey, edit `RegisterEventHotKey(...)` in `main.swift` and rebuild.
- Clipboard is polled every 0.5 s; two copies within the same half-second
  record only the latest (irrelevant for human-speed copying).
- Text only — images/files are not recorded.
- History is stored **unencrypted** on disk; don't copy secrets you care about
  (password-manager copies are skipped automatically).

## License

No license file yet — all rights reserved by the author unless one is added.