// ClipQueue — a minimal clipboard history manager for macOS.
//
// - Watches the clipboard and records every copied text (deduplicated).
// - Keeps at most 100 entries in LRU order (most recently used first,
//   least recently used evicted first). Persisted as JSON on disk.
// - Cmd+Shift+V pops up a menu of past clips; picking one copies it to the
//   clipboard and auto-pastes into the frontmost app (needs Accessibility
//   permission once; without it, it just copies and you press Cmd+V).
// - Also lives in the menu bar (📋 icon).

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

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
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
            me.showMenu()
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

    @objc func selectItem(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        store.touch(text) // selecting counts as a use → moves to front of LRU

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChangeCount = pb.changeCount // don't re-record our own write

        // Give the menu time to close and focus to return, then paste.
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
