// ClipQueue — a minimal clipboard history manager for macOS.
//
// - Watches the clipboard and records every copied text (deduplicated).
// - Keeps at most 100 entries in LRU order (most recently used first,
//   least recently used evicted first). Persisted as JSON on disk.
// - Cmd+Shift+V pops up a fuzzy-search panel of past clips; picking one copies
//   it to the clipboard and auto-pastes into the frontmost app (needs
//   Accessibility permission once; without it, it just copies and you press Cmd+V).
// - Also lives in the menu bar (📋 icon) with the full history list.

import AppKit
import Carbon.HIToolbox
import ApplicationServices

let maxItems = 100
let pollInterval: TimeInterval = 0.5

// MARK: - Persistent LRU store

final class Store {
    private(set) var items: [String] = []
    private let fileURL: URL

    init() {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipQueue", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("history.json")
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([String].self, from: data) {
            items = Array(saved.prefix(maxItems))
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// Move `text` to the front (most recently used). Evicts LRU tail past 100.
    func touch(_ text: String) {
        items.removeAll { $0 == text }
        items.insert(text, at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }
}

// MARK: - Fuzzy search picker (⌘⇧V)

/// Non-activating panel that can still receive keyboard input, so the
/// previously focused app stays frontmost for the synthetic paste.
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class Picker: NSObject, NSTextFieldDelegate, NSTableViewDataSource, NSWindowDelegate {
    private let panel: KeyablePanel
    private let searchField: NSTextField
    private let table: NSTableView
    private var allItems: [String] = []
    private var results: [String] = []
    private let onSelect: (String) -> Void

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
        let w: CGFloat = 480, h: CGFloat = 320, fieldH: CGFloat = 30, hintH: CGFloat = 20

        panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                             styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false
        for button: NSWindow.ButtonType in [.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }

        searchField = NSTextField(frame: NSRect(x: 10, y: h - fieldH - 8, width: w - 20, height: fieldH))
        searchField.placeholderString = "Fuzzy search clipboard history…"
        searchField.font = .systemFont(ofSize: 15)
        searchField.autoresizingMask = [.width, .minYMargin]

        let scroll = NSScrollView(frame: NSRect(x: 0, y: hintH, width: w, height: h - fieldH - hintH - 12))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        table = NSTableView(frame: scroll.bounds)
        table.headerView = nil
        table.backgroundColor = .clear
        table.rowHeight = 22
        table.intercellSpacing = NSSize(width: 0, height: 2)
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("clip"))
        col.width = w - 20
        table.addTableColumn(col)
        scroll.documentView = table

        let hint = NSTextField(labelWithString: "↑↓ navigate    ↵ copy & paste    esc close")
        hint.frame = NSRect(x: 10, y: 2, width: w - 20, height: hintH - 4)
        hint.font = .systemFont(ofSize: 10)
        hint.textColor = .secondaryLabelColor
        hint.autoresizingMask = [.width, .maxYMargin]

        super.init()
        panel.contentView?.addSubview(searchField)
        panel.contentView?.addSubview(scroll)
        panel.contentView?.addSubview(hint)
        searchField.delegate = self
        table.dataSource = self
        table.target = self
        table.action = #selector(rowClicked)
        panel.delegate = self
    }

    func show(items: [String]) {
        allItems = items
        searchField.stringValue = ""
        filter("")

        // Pop up near the mouse, clamped to the screen's visible frame.
        let mouse = NSEvent.mouseLocation
        var origin = NSPoint(x: mouse.x - 20, y: mouse.y - panel.frame.height - 8)
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - panel.frame.width - 8)
            origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - panel.frame.height - 8)
        }
        panel.setFrameOrigin(origin)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(searchField)
    }

    func close() { panel.orderOut(nil) }

    // MARK: Filtering

    /// Case-insensitive subsequence match. Scores consecutive runs and
    /// word-start hits higher; nil = no match.
    static func fuzzyScore(_ query: String, _ text: String) -> Int? {
        let q = Array(query.lowercased())
        let t = Array(text.lowercased())
        var qi = 0, score = 0, streak = 0, last = -2
        for (i, ch) in t.enumerated() where qi < q.count {
            if ch == q[qi] {
                streak = (i == last + 1) ? streak + 1 : 1
                score += 10 + streak * 5
                if i == 0 || t[i - 1] == " " || t[i - 1] == "\n" || t[i - 1] == "\t" { score += 15 }
                last = i
                qi += 1
            }
        }
        return qi == q.count ? score : nil
    }

    private func filter(_ query: String) {
        if query.isEmpty {
            results = allItems
        } else {
            results = allItems.enumerated()
                .compactMap { i, text -> (score: Int, lru: Int, text: String)? in
                    guard let s = Picker.fuzzyScore(query, text) else { return nil }
                    return (s, i, text)
                }
                .sorted { $0.score != $1.score ? $0.score > $1.score : $0.lru < $1.lru }
                .map { $0.text }
        }
        table.reloadData()
        if !results.isEmpty {
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            table.scrollRowToVisible(0)
        }
    }

    private func displayTitle(_ text: String) -> String {
        var line = text.replacingOccurrences(of: "\n", with: " ⏎ ")
            .replacingOccurrences(of: "\t", with: " ")
        line = line.trimmingCharacters(in: .whitespaces)
        return line.count > 100 ? String(line.prefix(100)) + "…" : line
    }

    // MARK: Table data / clicks

    func numberOfRows(in tableView: NSTableView) -> Int { results.count }

    func tableView(_ tableView: NSTableView, objectValueFor tableColumn: NSTableColumn?, row: Int) -> Any? {
        displayTitle(results[row])
    }

    @objc private func rowClicked() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        commit(row: row)
    }

    private func commit(row: Int) {
        guard row >= 0, row < results.count else { return }
        let text = results[row]
        close()
        onSelect(text)
    }

    private func moveSelection(_ delta: Int) {
        guard !results.isEmpty else { return }
        let row = max(0, min(results.count - 1, table.selectedRow + delta))
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    // MARK: Keyboard handling while the search field has focus

    func controlTextDidChange(_ obj: Notification) { filter(searchField.stringValue) }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)): moveSelection(-1); return true
        case #selector(NSResponder.moveDown(_:)): moveSelection(1); return true
        case #selector(NSResponder.insertNewline(_:)): commit(row: table.selectedRow); return true
        case #selector(NSResponder.cancelOperation(_:)): close(); return true
        default: return false
        }
    }

    // Clicking anywhere else dismisses the picker.
    func windowDidResignKey(_ notification: Notification) { close() }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    lazy var picker = Picker { [weak self] text in self?.select(text: text) }
    var statusItem: NSStatusItem!
    var timer: Timer?
    var lastChangeCount = NSPasteboard.general.changeCount
    var hotKeyRef: EventHotKeyRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu bar icon
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.title = "📋"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(showMenu)

        // Clipboard watcher
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.pollClipboard()
        }

        registerHotKey()
    }

    // MARK: Clipboard polling

    func pollClipboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        // Respect password managers etc. that mark their content private.
        let types = pb.types ?? []
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
        if types.contains(concealed) || types.contains(transient) { return }

        guard let text = pb.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.touch(text)
    }

    // MARK: Global hotkey (Cmd+Shift+V)

    func registerHotKey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { (_, _, userData) -> OSStatus in
            let me = Unmanaged<AppDelegate>.fromOpaque(userData!).takeUnretainedValue()
            me.showPicker()
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), nil)

        let hotKeyID = EventHotKeyID(signature: OSType(0x43_51_56_31), id: 1) // "CQV1"
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey),
                            hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: Popup menu

    func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        if store.items.isEmpty {
            let empty = NSMenuItem(title: "No clipboard history yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for (i, text) in store.items.enumerated() {
                let item = NSMenuItem(title: menuTitle(for: text, index: i),
                                      action: #selector(selectItem(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = text
                item.toolTip = String(text.prefix(2000))
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        let search = NSMenuItem(title: "Search…  ⌘⇧V", action: #selector(showPicker), keyEquivalent: "")
        search.target = self
        menu.addItem(search)
        let clear = NSMenuItem(title: "Clear History", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
        let quit = NSMenuItem(title: "Quit ClipQueue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        return menu
    }

    func menuTitle(for text: String, index: Int) -> String {
        var line = text.replacingOccurrences(of: "\n", with: " ⏎ ")
            .replacingOccurrences(of: "\t", with: " ")
        line = line.trimmingCharacters(in: .whitespaces)
        if line.count > 80 { line = String(line.prefix(80)) + "…" }
        return String(format: "%2d.  %@", index + 1, line)
    }

    @objc func showMenu() {
        let menu = buildMenu()
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc func showPicker() {
        picker.show(items: store.items)
    }

    @objc func selectItem(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        select(text: text)
    }

    func select(text: String) {
        store.touch(text) // selecting counts as a use → moves to front of LRU

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChangeCount = pb.changeCount // don't re-record our own write

        // Give the menu/panel time to close and focus to return, then paste.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.pasteToFrontmostApp()
        }
    }

    @objc func clearHistory() {
        store.clear()
    }

    // MARK: Auto-paste (synthetic Cmd+V)

    func pasteToFrontmostApp() {
        guard AXIsProcessTrusted() else {
            // First time: ask for Accessibility permission. The clip is already
            // on the clipboard, so the user can just press Cmd+V meanwhile.
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            return
        }
        let source = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
