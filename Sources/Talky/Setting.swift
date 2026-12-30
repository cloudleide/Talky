import SwiftUI

enum Setting: String {
    case practice = "Mit fn diktieren", login = "Beim Anmelden starten", update = "Täglich nach Updates suchen"
    case monitor = "Mikrofon testen", input = "Eingabegerät", gain = "Empfindlichkeit"
    case pill = "Kleine Aufnahmeanzeige einblenden", sound = "Signaltöne beim freihändigen Diktieren", pause =
        "Medienwiedergabe pausieren"
    case language = "Gesprochene Sprache", clean = "Füllwörter entfernen", model = "Sprachmodell", unload =
        "Arbeitsspeicher freigeben"
    case style = "Standard für alle Apps", format = "Listen und Korrekturen erkennen", apps = "Stil pro App"
    case remember = "Diktate speichern", visibility = "Verlauf im Hauptfenster anzeigen", clear = "Verlauf leeren…"
    case access = "Automatisches Einfügen", learn = "Aus Korrekturen lernen", paste = "Zwischenablage wiederherstellen"

    @MainActor func keywords(_ route: SettingsRoute) -> String {
        let s = route.s
        switch self {
        case .practice: return "Taste Tastatur Übung Üben Ausprobieren Doppeldruck practice keyboard"
        case .login: return "Login Autostart macOS startup"
        case .update: return "Version Aktualisierungen automatisch"
        case .monitor: return "Audio Pegel Mikrofontest"
        case .input: return "Audio " + s.inputName
        case .gain: return "Audio Lautstärke Verstärkung dB volume gain"
        case .pill: return "Overlay Pegel"
        case .sound: return "Ton Töne"
        case .pause: return "Musik Medien pausieren music"
        case .language: return "Erkennung Transkription transcription " + Talky.languages.map { tr($0.0) }.joined(separator: " ")
        case .clean: return "Pausenfüller äh ähm"
        case .model: return "Erkennung Modell lokal download laden " + Model.catalog.map(\.name).joined(separator: " ")
        case .unload: return "Modell Speicher entladen"
        case .style: return "Formatierung " + Style.allCases.map(\.name).joined(separator: " ")
        case .format: return "Formatierung Aufzählungen"
        case .apps: return (["Apps"] + s.appStyles.map(\.name)).joined(separator: " ")
        case .remember: return "Verlauf Texte Aufbewahrung lokal history transcripts"
        case .visibility: return "Ausblenden Verstecken hide"
        case .clear: return "Löschen Diktate"
        case .learn: return "Wörterbuch Schreibweisen Vorschläge Nachfragen dictionary suggestions"
        case .access: return "Zugriff Tastatur Bedienungshilfen"
        case .paste: return "Einfügen Kopieren"
        }
    }
}

extension PrefID {
    static let details: [PrefID] = [.audio, .language, .style, .privacy]
    var groupTitle: String { self == .general ? tr("Allgemein") : name }
    var options: [Setting] {
        switch self {
        case .general: return [.practice, .login, .update]
        case .audio: return [.monitor, .input, .gain, .pill, .sound, .pause]
        case .language: return [.language, .clean, .model, .unload]
        case .style: return [.style, .format, .apps]
        case .privacy: return [.remember, .visibility, .clear, .learn, .access, .paste]
        }
    }
}

extension Preferences {
    @ViewBuilder func setting(_ item: Setting) -> some View {
        let title = item.rawValue
        switch item {
        case .practice: intro
        case .login: toggle(title, Binding(get: { s.login }, set: s.setLogin))
        case .update: updateRow
        case .monitor: monitor
        case .input: microphoneChoice
        case .gain:
            HStack(spacing: 15) {
                label(title)
                Spacer()
                Slider(value: $s.gain, in: -12...24, step: 3).frame(width: 179)
                    .accessibilityLabel(tr(title)).accessibilityValue(gain)
                Text(gain).monospacedDigit().type(14, .medium).frame(width: 54, alignment: .trailing)
                    .accessibilityHidden(true)
            }.frame(height: 56)
        case .pill: toggle(title, $s.overlay).onChange(of: s.overlay) { _, enabled in if !enabled { s.hide() } }
        case .sound: toggle(title, $s.sounds)
        case .pause: toggle(title, $s.pause)
        case .language: choice(title, Talky.languages.map { tr($0.0) }, s.languageSelection)
        case .clean:
            if Model.canClean(s.model) {
                toggle(title, $s.clean, "Pausenfüller wie „äh“ und „ähm“ im Text weglassen.")
            } else {
                label(title, "Nur mit einem Cohere-Modell verfügbar.")
            }
        case .model: ModelSelection(app: s, downloads: s.downloads)
        case .unload:
            memory
        case .style: choice(title, Style.allCases.map(\.name), s.styleSelection, s.style.hint)
        case .format: toggle(title, $s.format, "Aus „Dienstag, nein, Mittwoch“ wird „Mittwoch“.")
        case .apps: appStyles
        case .remember:
            toggle(
                title, $s.remember,
                s.remember ? "Die letzten 30 Texte bleiben auf diesem Mac." : "Neue Diktate werden nicht gespeichert.")
        case .visibility: toggle(title, $s.historyVisible)
        case .clear:
            HStack {
                Text(
                    s.history.isEmpty
                        ? tr("Keine gespeicherten Diktate")
                        : s.history.count == 1 ? tr("1 gespeichertes Diktat") : tr("%lld gespeicherte Diktate", s.history.count)
                )
                .type(15).foregroundStyle(c.secondary)
                Spacer()
                if !s.history.isEmpty {
                    Button(tr(title), role: .destructive) { eraseHistory(s) }
                        .buttonStyle(.plain).foregroundStyle(Color(rgb: c.dark ? 0xFF8A80 : 0xBF3338)).type(14, .medium)
                }
            }.frame(height: 55)
        case .learn:
            choice(title, ["Automatisch", "Nachfragen", "Nie"].map { tr($0) }, learning, learningDescription)
        case .access: pasteAccess
        case .paste:
            toggle(title, $s.restore, "Nach dem Einfügen ist der vorherige Inhalt wieder verfügbar.")
        }
    }
    func rows(_ items: [Setting], indent: CGFloat = 0) -> some View {
        ForEach(items, id: \.self) { item in
            setting(item)
            if item != items.last && item != .monitor && item != .practice { rule(indent) }
        }
    }
    @ViewBuilder var results: some View {
        let pages = route.results
        if pages.isEmpty {
            ContentUnavailableView(
                "Keine Treffer", systemImage: "magnifyingglass", description: Text("Versuche es mit „Mikrofon“ oder „Verlauf“.")
            )
            .frame(maxWidth: .infinity).padding(.top, 70)
        } else {
            ForEach(pages, id: \.self) { page in
                HStack(spacing: 10) {
                    Image(systemName: page.icon).font(.system(size: 17, weight: .medium)).foregroundStyle(c.accent)
                    Text(page.groupTitle).type(18, .semibold, -0.36).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if page != .general {
                        Button {
                            route.select(page)
                        } label: {
                            HStack(spacing: 5) {
                                Text("Alle anzeigen").type(14, .medium); Image(systemName: "chevron.right").type(11, .semibold)
                            }
                            .foregroundStyle(c.accent)
                        }.buttonStyle(.plain).accessibilityLabel(tr("Alle Einstellungen für %@", page.name))
                    }
                }.padding(.top, 26).padding(.bottom, 9)
                rows(route.matches(in: page))
            }
        }
    }
}
