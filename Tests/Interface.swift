import AppKit
import SwiftUI

/// Run in an isolated application bundle so editing sample dictations never touches users' data.
@main struct InterfaceTests {
    @MainActor static func main() {
        guard let domain = Bundle.main.bundleIdentifier, domain.hasPrefix("local.talky.uiTest.") else {
            fatalError("Use Tests/interface.sh")
        }
        defer { prefs.removePersistentDomain(forName: domain) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let app = Talky()
        app.configureCommands()
        let main = Workspace(app)
        app.workspace = main
        let preferences = SettingsWindow(app)
        app.preferences = preferences

        let commands = NSApp.mainMenu!.items.flatMap { $0.submenu?.items ?? [] }
        for (key, action) in [("1", #selector(Talky.openHistory)), ("2", #selector(Talky.openWords)),
                              ("3", #selector(Talky.openClips)), (",", #selector(Talky.openPreferences))] {
            precondition(commands.contains { $0.keyEquivalent == key && $0.action == action && $0.target === app })
        }
        for page in SectionID.allCases {
            main.modes.selectedIndex = page.rawValue
            precondition(NSApp.sendAction(main.modes.action!, to: main.modes.target, from: main.modes))
            precondition(app.page == page && main.search.searchField.placeholderString == page.placeholder)
        }
        let route = preferences.route
        for page in PrefID.allCases {
            preferences.display(page)
            precondition(app.prefPage == page && preferences.win.title == page.name)
            if page != .general { route.back() }
            precondition(app.prefPage == .general)
            for option in page.options {
                route.query = tr(option.rawValue)
                precondition(route.matches(in: page).contains(option), option.rawValue)
            }
        }
        route.query = "  " + tr("Empfindlichkeit").uppercased() + " "
        precondition(route.results == [.audio] && route.matches(in: .audio) == [.gain])
        route.query = "no setting with this name"
        precondition(route.results.isEmpty)
        route.back()
        precondition(route.query.isEmpty)
        app.history = [Entry(text: "Beispiel eins"), Entry(text: "Beispiel zwei")]
        main.show(.history)
        main.find()
        main.search.searchField.stringValue = "ZWEI"
        main.controlTextDidChange(Notification(name: NSText.didChangeNotification))
        precondition(app.visible.count == 1)
        app.remove(app.visible[0])
        precondition(app.history.count == 1)
        app.notice?.undo?()
        precondition(app.history.count == 2 && app.visible[0].text == "Beispiel zwei")
        main.show(.terms)
        precondition(app.query.isEmpty && main.search.searchField.stringValue.isEmpty)
        let lesson = Lesson()
        lesson.press()
        lesson.release()
        precondition(lesson.phase == .complete && !app.recording && app.recorder == nil)
        print("Interface OK ·", Bundle.main.preferredLocalizations.first ?? "default")
    }
}
