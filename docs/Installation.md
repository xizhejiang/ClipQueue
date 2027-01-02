# Installation

## Requirements

- macOS 12 (Monterey) or later
- Xcode Command Line Tools: `xcode-select --install`
  (full Xcode is **not** required)

## Build from source

```sh
git clone git@github.com:xizhejiang/ClipQueue.git
cd ClipQueue
./build.sh
open ClipQueue.app
```

`build.sh` does three things:

1. Compiles `main.swift` with `swiftc -O` into `ClipQueue.app/Contents/MacOS/ClipQueue`
2. Writes `Contents/Info.plist` (`LSUIElement` = menu-bar only, no Dock icon)
3. Ad-hoc code-signs the bundle (`codesign --sign -`) so the app has a stable
   identity — this is what lets the Accessibility permission survive rebuilds

The app appears as a 📋 icon in the menu bar. There is no window and no Dock icon.

## Accessibility permission (for auto-paste)

Selecting a clip copies it and then simulates ⌘V in the frontmost app. That
requires Accessibility access:

1. The first time you pick a clip, macOS shows the permission prompt.
2. Enable **ClipQueue** in System Settings → Privacy & Security → Accessibility.
3. Quit and reopen ClipQueue if auto-paste doesn't work immediately after granting.

Without the permission everything still works — picking a clip just copies it,
and you press ⌘V yourself.

## Start at login

System Settings → General → Login Items → “+” → choose `ClipQueue.app`.

## Uninstall

1. Quit ClipQueue from the 📋 menu.
2. Delete `ClipQueue.app` (and the Login Item if you added one).
3. Optionally delete the history: `rm -rf ~/Library/Application\ Support/ClipQueue`
4. Remove ClipQueue from Privacy & Security → Accessibility.