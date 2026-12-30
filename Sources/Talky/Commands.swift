import AppKit

// Talky stays in the menu bar. A regular Mac menu and Dock icon accompany its windows.
@MainActor extension Talky {
    private var appWindows: [NSWindow] {
        [workspace?.win, preferences?.win, practice?.win].compactMap { $0 }
    }

    private func present(_ window: NSWindow) {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func closingWindow(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, appWindows.contains(closing) else { return }
        DispatchQueue.main.async {
            if !self.appWindows.contains(where: { $0.isVisible || $0.isMiniaturized }) {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openHistory() }
        return true
    }

    func open(_ page: SectionID) {
        refresh()
        if workspace == nil { workspace = Workspace(self) }
        guard let workspace else { return }
        if editor == nil { workspace.show(page) }
        present(workspace.win)
    }

    @objc func openHistory() { open(.history) }
    @objc func openWords() { open(.terms) }
    @objc func openClips() { open(.clips) }
    @objc func openPreferences() { settings(.general) }
    @objc func openPrivacySettings() { settings(.privacy) }
    @objc func openAudio() { settings(.audio) }
    @objc func openStyle() { settings(.style) }
    @objc func openModels() { settings(.language) }

    func settings(_ page: PrefID) {
        refresh()
        choices = Model.installed
        if preferences == nil { preferences = SettingsWindow(self) }
        guard let preferences else { return }
        preferences.display(page)
        present(preferences.win)
    }

    @objc func openPractice() {
        guard !recording, !busy else { return }
        if testing { cancel() }
        if practice == nil { practice = PracticeWindow() }
        guard let practice else { return }
        practice.lesson.cancel()
        present(practice.win)
    }

    func handleFn(_ down: Bool) {
        if let practice, practice.win.isKeyWindow, !recording {
            if down { practice.lesson.press() } else { practice.lesson.release() }
            return
        }
        press(down)
    }

    @objc private func search() {
        if let preferences, preferences.win.isKeyWindow {
            preferences.route.find()
        } else if editor == nil {
            if workspace?.win.isKeyWindow != true { open(page) }
            workspace?.find()
        }
    }

    @objc private func newWord() { guard editor == nil else { return }; openWords(); beginNew() }
    @objc private func newSnippet() { guard editor == nil else { return }; openClips(); beginNew() }
    @objc private func toggleHistory() { historyVisible.toggle(); openHistory() }
    @objc private func appearance(_ sender: NSMenuItem) {
        NSApp.appearance = [nil, NSAppearance(named: .aqua), NSAppearance(named: .darkAqua)][sender.tag]
        sender.menu?.items.forEach { if $0.action == sender.action { $0.state = $0 === sender ? .on : .off } }
    }

    func makeOptions() -> NSMenu {
        let menu = NSMenu()
        [
            item("Neues Wort…", #selector(newWord), "character.book.closed"),
            item("Neuer Baustein…", #selector(newSnippet), "text.badge.plus"),
            .separator(),
            item(
                historyVisible ? "Verlauf ausblenden" : "Verlauf einblenden", #selector(toggleHistory),
                historyVisible ? "eye.slash" : "eye"),
            item("Statistik…", #selector(showStats), "chart.bar"),
            .separator(),
            item("Diktieren üben…", #selector(openPractice), "keyboard"),
            item("Mikrofon…", #selector(openAudio), "mic"),
            item("Schreibstil…", #selector(openStyle), "textformat"),
            item("Einstellungen …", #selector(openPreferences), "gearshape", key: ","),
        ].forEach(menu.addItem)
        menu.delegate = self
        return menu
    }

    @objc private func showStats() {
        let alert = NSAlert()
        alert.messageText = tr("Statistik")
        let time = Duration.seconds(stats.saved).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow))
        alert.informativeText =
            tr("%@ Diktate · %@ Wörter · %@ gespart", stats.count.formatted(), stats.words.formatted(), time)
            + "\n\n" + tr("Gespart gegenüber Tippen mit 40 Wörtern pro Minute.")
        if let window = workspace?.win { alert.beginSheetModal(for: window) }
    }

    func configureCommands() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(closingWindow), name: NSWindow.willCloseNotification, object: nil)
        let bar = NSMenu()
        func top(_ name: String) -> NSMenu {
            let menu = NSMenu(title: tr(name))
            let parent = NSMenuItem()
            bar.addItem(parent)
            parent.submenu = menu
            return menu
        }
        let app = top("Talky")
        app.addItem(
            withTitle: tr("Über Talky"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(item("Einstellungen …", #selector(openPreferences), "gearshape", key: ","))
        app.addItem(.separator())
        let services = NSMenuItem(title: tr("Dienste"), action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: services.title)
        app.addItem(services)
        NSApp.servicesMenu = services.submenu
        app.addItem(.separator())
        app.addItem(withTitle: tr("Talky ausblenden"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: tr("Andere ausblenden"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h"
        ).keyEquivalentModifierMask = [.command, .option]
        app.addItem(
            withTitle: tr("Alle einblenden"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(item("Talky beenden", #selector(quit), "power", key: "q"))

        let file = top("Ablage")
        let word = item("Neues Wort…", #selector(newWord), "character.book.closed", key: "n")
        word.keyEquivalentModifierMask = [.command, .shift]
        file.addItem(word)
        let snippet = item("Neuer Baustein…", #selector(newSnippet), "text.badge.plus", key: "n")
        snippet.keyEquivalentModifierMask = [.command, .option]
        file.addItem(snippet)
        file.addItem(.separator())
        file.addItem(withTitle: tr("Fenster schließen"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = top("Bearbeiten")
        for (title, action, key) in [
            ("Widerrufen", Selector(("undo:")), "z"), ("Wiederholen", Selector(("redo:")), "Z"),
            ("Ausschneiden", #selector(NSText.cut(_:)), "x"), ("Kopieren", #selector(NSText.copy(_:)), "c"),
            ("Einsetzen", #selector(NSText.paste(_:)), "v"), ("Alles auswählen", #selector(NSText.selectAll(_:)), "a"),
        ] { edit.addItem(withTitle: tr(title), action: action, keyEquivalent: key) }
        edit.addItem(.separator())
        edit.addItem(item("Suchen…", #selector(search), "magnifyingglass", key: "f"))

        let dictation = top("Diktat")
        dictation.addItem(item("Aufnahme starten", #selector(toggle), "mic", key: "n"))
        dictation.addItem(item("Letztes Diktat kopieren", #selector(copyLast), "doc.on.doc", key: "C"))
        dictation.addItem(item("Letztes Diktat korrigieren …", #selector(correctLast), "pencil"))
        dictation.addItem(.separator())
        dictation.addItem(item("Modelle", #selector(openModels), "cpu"))
        dictation.delegate = self

        let view = top("Darstellung")
        view.addItem(item("Diktate", #selector(openHistory), "waveform", key: "1"))
        view.addItem(item("Wörterbuch", #selector(openWords), "text.book.closed", key: "2"))
        view.addItem(item("Bausteine", #selector(openClips), "text.quote", key: "3"))
        view.addItem(.separator())
        for (i, pair) in [("Wie macOS", "circle.lefthalf.filled"), ("Hell", "sun.max"), ("Dunkel", "moon")].enumerated() {
            let button = item(pair.0, #selector(appearance(_:)), pair.1)
            button.tag = i
            button.state = i == 0 ? .on : .off
            view.addItem(button)
        }
        view.addItem(.separator())
        view.addItem(withTitle: tr("Vollbild ein/aus"), action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
            .keyEquivalentModifierMask = [.command, .control]
        let window = top("Fenster")
        window.addItem(withTitle: tr("Im Dock ablegen"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: tr("Zoomen"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(
            withTitle: tr("Alle nach vorne bringen"), action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = window
        let help = top("Hilfe")
        help.addItem(item("Diktieren üben…", #selector(openPractice), "keyboard"))
        NSApp.helpMenu = help
        NSApp.mainMenu = bar
    }
}

extension Talky: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        if let visibility = menu.items.first(where: { $0.action == #selector(toggleHistory) }) {
            visibility.title = tr(historyVisible ? "Verlauf ausblenden" : "Verlauf einblenden")
            visibility.image = NSImage(systemSymbolName: historyVisible ? "eye.slash" : "eye", accessibilityDescription: nil)
        }
        guard let first = menu.items.first, first.action == #selector(toggle) else { return }
        first.title = toggleItem.title
        first.image = toggleItem.image
    }
}
