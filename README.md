# ClipQueue

A minimal clipboard history manager for macOS (single Swift file, no dependencies).

- Records every copied text, deduplicated, newest/most-used first.
- Keeps at most **100** entries — least-recently-used are evicted first (LRU).
- Persisted to `~/Library/Application Support/ClipQueue/history.json`.
- **⌘⇧V** (Cmd+Shift+V) pops up a menu at the mouse to pick a past clip.
  Selecting one copies it and auto-pastes into the current app.
- Also available via the 📋 menu-bar icon (Clear History / Quit there).
- Skips clipboard content marked private by password managers
  (`org.nspasteboard.ConcealedType` / `TransientType`).

## Build & run

```sh
./build.sh          # needs only Xcode Command Line Tools
open ClipQueue.app
```

## Permissions

Auto-paste needs **Accessibility** permission (System Settings → Privacy &
Security → Accessibility → enable ClipQueue). The first selection triggers the
prompt; until granted, selecting just copies — press ⌘V yourself. If auto-paste
doesn't work right after granting, quit and reopen the app.

## Start at login

System Settings → General → Login Items → “+” → choose `ClipQueue.app`.

## Notes

- ⌘⇧V overrides “Paste and Match Style” system-wide while ClipQueue runs.
  To change the hotkey, edit `RegisterEventHotKey(...)` in `main.swift` and rebuild.
- Clipboard is polled every 0.5 s; two copies within the same half-second
  record only the latest (irrelevant for human-speed copying).
- Text only — images/files are not recorded.
