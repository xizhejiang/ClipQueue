# ClipQueue Documentation

ClipQueue is a minimal clipboard history manager for macOS, built as a single
Swift file with no dependencies. It lives in the menu bar, records every text
you copy, and lets you re-paste anything from your history with **⌘⇧V** —
a fuzzy-search panel: type to filter, ↵ to paste.

## Pages

- **[Installation](Installation.md)** — build from source, permissions, start at login
- **[Usage](Usage.md)** — hotkey, menu-bar menu, picking and clearing clips
- **[How It Works](How-It-Works.md)** — architecture of the single-file app
- **[FAQ & Troubleshooting](FAQ-and-Troubleshooting.md)** — common issues and limits

## At a glance

| | |
|---|---|
| Platform | macOS 12+ |
| Language | Swift (single file, AppKit + Carbon) |
| Dependencies | None — only Xcode Command Line Tools to build |
| History size | 100 entries, LRU eviction |
| Storage | `~/Library/Application Support/ClipQueue/history.json` |
| Hotkey | ⌘⇧V (Cmd+Shift+V) → fuzzy search panel |
| Privacy | Skips password-manager clipboard marks; text only |

Source: <https://github.com/xizhejiang/ClipQueue>