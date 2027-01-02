# FAQ & Troubleshooting

## Auto-paste doesn't work — it only copies

Accessibility permission is missing or stale:

1. System Settings → Privacy & Security → Accessibility → enable **ClipQueue**.
2. **Quit and reopen** the app after granting — the check is cached.
3. If you rebuilt the app and the entry looks enabled but pasting fails,
   remove ClipQueue from the list (“−”) and re-add the fresh build.

Until it works, picking a clip still copies it — just press ⌘V yourself.

## ⌘⇧V stopped doing “Paste and Match Style”

Expected: ClipQueue registers ⌘⇧V globally while it runs. Either quit ClipQueue
to get the system behavior back, or rebind the hotkey in `main.swift`
(`RegisterEventHotKey`, e.g. use `kVK_ANSI_C` for ⌘⇧C) and rebuild.

## A clip I copied isn't in the history

Check the exclusion rules:

- It was an image/file, not text.
- It came from a password manager (concealed/transient pasteboard marks are
  deliberately skipped).
- It was whitespace-only.
- You copied twice within 0.5 s — only the last copy in that window is kept.
- History is full (100) and the item was the least-recently-used — it was evicted.

## Where is my history stored? Is it encrypted?

`~/Library/Application Support/ClipQueue/history.json` — a plain JSON array of
strings, **unencrypted**. Anyone/anything with access to your user account can
read it. Don't copy secrets you care about; password-manager copies are skipped
automatically, but manual copies of secrets are not.

To wipe it: **Clear History** in the 📋 menu (also clears the file).

## The picked clip pastes into the wrong app

Auto-paste fires 0.15 s after selection into whatever is frontmost. If you
switch apps in that instant, the paste lands there. Pick the clip while the
target app is focused.

## How do I change the history limit or poll interval?

Top of `main.swift`:

```swift
let maxItems = 100
let pollInterval: TimeInterval = 0.5
```

Edit and `./build.sh`.

## Does it phone home / collect telemetry?

No. There is no network code at all — the app is one Swift file you can read
in a few minutes.

## Menu bar icon disappeared

macOS hides overflow menu-bar items on notch MacBooks when space is tight.
Quit other menu-bar apps or use a manager like Ice/Bartender; ⌘⇧V still works
even if the icon is hidden.