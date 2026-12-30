import AppKit
import SwiftUI

enum SectionID: Int, CaseIterable {
    case history, terms, clips
    var name: String { tr(["Diktate", "Wörterbuch", "Bausteine"][rawValue]) }
    var icon: String { ["waveform", "text.book.closed", "text.quote"][rawValue] }
    var action: String { tr(["Diktat starten", "Neues Wort", "Neuer Baustein"][rawValue]) }
    var placeholder: String { tr(["Diktate suchen", "Wörter suchen", "Bausteine suchen"][rawValue]) }
}
enum PrefID: Int, CaseIterable {
    case general, audio, language, style, privacy
    var name: String {
        tr(["Einstellungen", "Mikrofon & Aufnahme", "Sprache & Modell", "Schreibstil", "Datenschutz"][rawValue])
    }
    var icon: String { ["gearshape", "mic", "globe", "textformat", "lock"][rawValue] }
}
let space = NSToolbarItem.Identifier.flexibleSpace
@MainActor
final class Workspace: NSObject, NSToolbarDelegate, NSSearchFieldDelegate, NSWindowDelegate {
    let s: Talky
    let win: NSWindow
    let modes = NSToolbarItemGroup(
        itemIdentifier: .init("switch"), titles: SectionID.allCases.map(\.name),
        selectionMode: .selectOne, labels: nil, target: nil, action: nil)
    let opener = NSToolbarItem(itemIdentifier: .init("showSearch"))
    let search = NSSearchToolbarItem(itemIdentifier: .init("seek"))
    let more = NSMenuToolbarItem(itemIdentifier: .init("more"))
    let bar = NSToolbar(
        identifier: "TalkyLibrary")
    let host: NSHostingView<Workbench>
    init(_ data: Talky) {
        s = data
        win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 872, height: 694),
            styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        host = NSHostingView(rootView: Workbench(s: data))
        super.init()
        win.isReleasedWhenClosed = false
        win.title = "Talky"
        win.titleVisibility = .visible
        win.toolbarStyle = .unified
        win.minSize = NSSize(width: 704, height: 510)
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.backgroundColor = NSColor(name: nil) { app in
            NSColor(Palette(dark: app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua).base)
        }
        for id in SectionID.allCases {
            let item = modes.subitems[id.rawValue]
            item.image = NSImage(systemSymbolName: id.icon, accessibilityDescription: id.name)
            item.toolTip = id.name + "  ⌘" + String(id.rawValue + 1)
        }
        modes.label = tr("Ansicht")
        modes.controlRepresentation = .expanded
        modes.selectedIndex = data.page.rawValue
        modes.target = self
        modes.action = #selector(change)
        more.label = tr("Optionen")
        more.toolTip = tr("Weitere Aktionen")
        more.image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: tr("Optionen"))
        more.showsIndicator = false
        more.menu = s.makeOptions()
        opener.label = tr("Suchen")
        opener.toolTip = tr("Suchen  ⌘F")
        opener.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: tr("Suchen"))
        opener.target = self
        opener.action = #selector(beginFind)
        search.label = tr("Suchen")
        search.toolTip = tr("Suchen  ⌘F")
        search.preferredWidthForSearchField = 173
        search.resignsFirstResponderWithCancel = true
        search.searchField.placeholderString = data.page.placeholder
        search.searchField.delegate = self
        bar.delegate = self
        bar.autosavesConfiguration = false
        bar.displayMode = .iconOnly
        bar.centeredItemIdentifiers = [modes.itemIdentifier]
        win.toolbar = bar
        win.delegate = self
        host.sizingOptions = []
        win.contentView = host
        win.setFrame(NSRect(x: 0, y: 0, width: 872, height: 694), display: true)
        win.center()
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [search.itemIdentifier]
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [space, modes.itemIdentifier, space, opener.itemIdentifier, more.itemIdentifier]
    }
    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        if id == modes.itemIdentifier { return modes }
        if id == opener.itemIdentifier { return opener }
        if id == search.itemIdentifier { return search }
        if id == more.itemIdentifier { return more }
        return nil
    }
    func show(_ id: SectionID) {
        stopFind()
        s.notice = nil
        s.page = id
        modes.selectedIndex = id.rawValue
        search.searchField.placeholderString = id.placeholder

    }
    @objc func beginFind() { find() }
    func windowDidResize(_ notification: Notification) { adapt() }
    func adapt() {
        let small = bar.items.contains(where: { $0 === search }) && win.frame.width < 804
        modes.controlRepresentation = small ? .collapsed : .expanded
    }
    func find() {

        if let n = bar.items.firstIndex(where: { $0 === opener }) {
            bar.removeItem(at: n)
            bar.insertItem(withItemIdentifier: search.itemIdentifier, at: n)
        }
        adapt()
        search.beginSearchInteraction()
    }
    func stopFind() {
        guard let n = bar.items.firstIndex(where: { $0 === search }) else {
            s.query = ""
            return
        }
        bar.removeItem(at: n)
        bar.insertItem(withItemIdentifier: opener.itemIdentifier, at: n)
        s.query = ""
        search.searchField.stringValue = ""
        adapt()
    }
    func controlTextDidChange(_ obj: Notification) { s.query = search.searchField.stringValue }
    func searchFieldDidEndSearching(_ sender: NSSearchField) { s.query = "" }
    func controlTextDidEndEditing(_ obj: Notification) {
        if search.searchField.stringValue.isEmpty {
            DispatchQueue.main.async { [weak self] in
                if self?.search.searchField.currentEditor() == nil { self?.stopFind() }
            }
        }
    }
    @objc func change(_ sender: Any) {
        if let id = SectionID(rawValue: modes.selectedIndex) { show(id) }
    }
}
