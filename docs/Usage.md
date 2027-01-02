# Usage

## Recording clips

Just copy text as usual (⌘C anywhere). ClipQueue watches the clipboard and
records every new text automatically:

- **Deduplicated** — copying the same text again moves it to the top instead of
  adding a second entry.
- **LRU order** — most recently copied *or picked* items come first.
- **100 entries max** — the least-recently-used entry is evicted when full.
- History survives restarts (saved to disk on every change).

## Picking a past clip — fuzzy search panel

Press **⌘⇧V** (Cmd+Shift+V) anywhere. A search panel pops up near the mouse:

```
┌──────────────────────────────────────┐
│ Fuzzy search clipboard history…      │
├──────────────────────────────────────┤
│ most recent clip…                    │
│ previous clip…                       │
│ …                                    │
├──────────────────────────────────────┤
│ ↑↓ navigate   ↵ copy & paste   esc   │
└──────────────────────────────────────┘
```

- **Type to filter.** Matching is fuzzy: the query's characters just need to
  appear in order, not contiguously — `gml` matches `gmail.com`. Case-insensitive.
  Results are ranked: consecutive character runs and word-start matches score
  higher; ties keep the LRU order.
- **↑ / ↓** move the selection, **↵** picks it, **Esc** (or clicking anywhere
  else) closes the panel. A single click on a row also picks it.
- With an empty query you see the full history, most recently used first.
- Picking a clip copies it to the clipboard **and auto-pastes** into the app
  you were using (needs [Accessibility permission](Installation.md#accessibility-permission-for-auto-paste)).
  The panel never steals activation from that app.
- Picking an entry counts as a use — it moves to the top of the history.

## Menu-bar icon

Click the 📋 icon for the full history as a classic menu (numbered entries,
truncated to 80 characters, hover for a 2000-character tooltip), plus:

- **Search… ⌘⇧V** — opens the fuzzy search panel
- **Clear History** — wipes all entries, including the file on disk
- **Quit ClipQueue**

## What is *not* recorded

- Images, files, and other non-text clipboard content.
- Whitespace-only text.
- Content marked private by password managers
  (`org.nspasteboard.ConcealedType` / `org.nspasteboard.TransientType`).
- Two copies within the same 0.5 s polling window — only the latest is kept.