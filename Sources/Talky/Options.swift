import SwiftUI
import AVFoundation

extension Talky {
    static let languages = [
        ("Automatisch", ""), ("Deutsch", "de"), ("Englisch", "en"), ("Französisch", "fr"), ("Spanisch", "es"),
        ("Italienisch", "it"),
    ]
    var languageSelection: Binding<Int> {
        Binding(get: { Self.languages.firstIndex { $0.1 == self.language } ?? 0 }, set: { self.language = Self.languages[$0].1 })
    }
    var languageName: String { tr(Self.languages[languageSelection.wrappedValue].0) }
    var modelName: String {
        guard choices.contains(model) else { return tr("Modell wählen") }
        return Model.catalog.first { $0.file == model }?.name ?? tr("Modell wählen")
    }
    var styleSelection: Binding<Int> {
        Binding(get: { Style.allCases.firstIndex(of: self.style) ?? 0 }, set: { self.style = Style.allCases[$0] })
    }
}

extension Preferences {
    var microphoneChoice: some View {
        var devices = [("", tr("Systemstandard"))] + Recorder.devices.map { ($0.uniqueID, $0.localizedName) }
        if !devices.contains(where: { $0.0 == s.input }) { devices.append((s.input, tr("%@ – nicht verbunden", s.inputName))) }
        let options = devices
        let active = Binding(
            get: { options.firstIndex { $0.0 == s.input } ?? 0 },
            set: { i in
                if s.testing { s.cancel() }
                s.inputName = options[i].1
                s.input = options[i].0
            })
        return choice(Setting.input.rawValue, options.map(\.1), active)
    }
    var memory: some View {
        let intervals = [0, 30, 60, 120, 300, 600, 900, 1800, 3600]
        let options = intervals.map { value in
            if value == 0 { return tr("Sofort") }
            if value == 30 { return tr("Nach 30 Sekunden") }
            return tr("Nach %lld Min.", value / 60)
        }
        let selected = Binding(get: { intervals.firstIndex(of: s.timeout) ?? 4 }, set: { s.timeout = intervals[$0] })
        return VStack(spacing: 0) {
            choice(Setting.unload.rawValue, options, selected, "Das Modell bleibt auf diesem Mac installiert.")
            HStack {
                Text(tr(s.loaded ? "Modell ist geladen" : "Kein Modell geladen")).type(14).foregroundStyle(c.secondary)
                Spacer()
                Button("Jetzt entladen") { s.unload() }.disabled(!s.loaded || s.busy || s.recording)
            }.frame(height: 42)
        }
    }
    var updateRow: some View {
        VStack(spacing: 0) {
            toggle(Setting.update.rawValue, $s.updates)
            HStack(spacing: 8) {
                Text("Talky \(Talky.version)").type(13).foregroundStyle(c.secondary)
                if let release = s.release {
                    Button(tr("Version %@ ist verfügbar", release.version)) { s.openRelease() }.buttonStyle(.link)
                } else if s.current {
                    Label("Aktuell", systemImage: "checkmark").foregroundStyle(c.secondary)
                }
                Spacer()
                Button("Jetzt prüfen") { s.checkForUpdate(force: true) }.buttonStyle(.link).foregroundStyle(c.accent)
            }.padding(.top, 10)
        }
    }
    var learningDescription: String {
        if !s.learn { return tr("Neue Wörter nur von Hand hinzufügen.") }
        if !s.canPaste {
            return tr(
                "Das Lernen im Textfeld braucht das automatische Einfügen. Wörter kannst du selbst eintragen oder über „Letztes Diktat korrigieren“ im Menü beibringen."
            )
        }
        return tr(s.auto ? "Eindeutige Schreibweisen direkt übernehmen." : "Neue Schreibweisen zuerst vorschlagen.") + " "
            + tr("Dafür liest Talky nach dem Diktat kurz das Textfeld der Ziel-App.")
    }
    var pasteAccess: some View {
        HStack(spacing: 20) {
            label(
                Setting.access.rawValue,
                s.canPaste
                    ? nil
                    : "macOS muss das Senden von Tasteneingaben erlauben. Bis dahin liegt jedes Diktat in der Zwischenablage.")
            Spacer(minLength: 0)
            if s.canPaste {
                Label("Aktiv", systemImage: "checkmark.circle").type(14, .medium).foregroundStyle(c.secondary)
            } else {
                Button("Aktivieren") { s.enablePaste() }.buttonStyle(PrimaryAction()).fixedSize()
            }
        }.frame(minHeight: 51)
    }
    var candidates: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { running in
            running.activationPolicy == .regular && running != .current && running.bundleIdentifier != nil
                && !s.appStyles.contains { $0.id == running.bundleIdentifier }
        }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }
    var appStyles: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                section(Setting.apps.rawValue)
                Spacer()
                Menu {
                    let apps = candidates
                    if apps.isEmpty { Text("Öffne zuerst eine weitere App.") }
                    ForEach(apps, id: \.processIdentifier) { app in
                        if let bundle = app.bundleIdentifier {
                            Button(app.localizedName ?? bundle) {
                                guard !s.appStyles.contains(where: { $0.id == bundle }) else { return }
                                s.appStyles.append(AppStyle(id: bundle, name: app.localizedName ?? bundle, style: s.style))
                            }
                        }
                    }
                } label: {
                    Label("App hinzufügen", systemImage: "plus").foregroundStyle(c.accent).type(14, .medium)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            }.frame(height: 32)
            if s.appStyles.isEmpty {
                Text("Öffne eine App und füge sie hier hinzu, um ihr einen eigenen Schreibstil zu geben.")
                    .type(14).lineSpacing(3).foregroundStyle(c.secondary).padding(.top, 10)
            }
            ForEach(s.appStyles) { entry in
                let selected = Binding(
                    get: { Style.allCases.firstIndex(of: entry.style) ?? 0 },
                    set: { i in
                        if let index = s.appStyles.firstIndex(where: { $0.id == entry.id }) {
                            s.appStyles[index].style = Style.allCases[i]
                        }
                    })
                HStack(spacing: 12) {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.id) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 32, height: 32)
                    } else {
                        Image(systemName: "app.dashed").frame(width: 32)
                    }
                    Text(entry.name).type(16).lineLimit(1).help(entry.name)
                    Spacer(minLength: 0)
                    menu(tr("Schreibstil für %@", entry.name), Style.allCases.map(\.name), selected)
                    ActionIcon(name: "minus.circle", tip: "Entfernen", colors: c) { s.appStyles.removeAll { $0.id == entry.id } }
                }.frame(height: 55)
                if entry.id != s.appStyles.last?.id { rule(44) }
            }
        }
    }
}

@MainActor func eraseHistory(_ app: Talky) {
    guard let window = app.preferences?.win else { return }
    let alert = NSAlert()
    alert.messageText = tr("Alle Diktate löschen?")
    alert.informativeText = tr("Alle gespeicherten Diktate werden von diesem Mac entfernt. Das Wörterbuch bleibt erhalten.")
    alert.addButton(withTitle: tr("Abbrechen"))
    alert.addButton(withTitle: tr("Löschen")).hasDestructiveAction = true
    alert.beginSheetModal(for: window) { response in
        if response == .alertSecondButtonReturn {
            app.history = []
            app.last = nil
            app.notice = nil
        }
    }
}

struct ModelSelection: View {
    @ObservedObject var app: Talky
    @ObservedObject var downloads: Downloads
    @Environment(\.colorScheme) var scheme
    @State private var expanded = false
    var colors: Palette { Palette(dark: scheme == .dark) }
    var required: Bool { !app.choices.contains(app.model) }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                expanded.toggle()
            } label: {
                HStack {
                    Text("Sprachmodell").type(16)
                    Spacer()
                    Text(app.modelName).type(15, .medium).foregroundStyle(colors.accent)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").type(12, .medium).foregroundStyle(colors.accent)
                }.frame(height: 53)
            }.buttonStyle(SettingHit(c: colors))
            if expanded {
                if required {
                    Text(
                        "Lade ein Modell und wähle es zum Diktieren aus. Für den Einstieg empfehlen wir Cohere Transcribe 2 Nano."
                    )
                    .type(14).foregroundStyle(colors.secondary).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Model.catalog) { model in
                    HStack {
                        Text(model.name).type(15, .medium)
                        Text(ByteCountFormatter.string(fromByteCount: model.size, countStyle: .file)).type(13).foregroundStyle(
                            colors.secondary)
                        Spacer()
                        if model.file == app.model && !required {
                            Label("Aktiv", systemImage: "checkmark.circle.fill").foregroundStyle(colors.accent)
                        } else if app.choices.contains(model.file) {
                            Button("Auswählen") {
                                app.model = model.file; app.unload()
                            }.disabled(app.busy || app.recording)
                        } else if downloads.active == model.file {
                            ProgressView().controlSize(.small)
                            Button("Abbrechen") { downloads.cancel() }
                        } else {
                            Button("Laden") {
                                downloads.fetch(model) {
                                    app.choices = Model.installed
                                    if !app.choices.contains(app.model), app.choices.contains(model.file) {
                                        app.model = model.file
                                    }
                                }
                            }.disabled(downloads.active != nil)
                        }
                    }.frame(height: 39)
                }
                Text("Downloads von Hugging Face · handy-computer").type(13).foregroundStyle(colors.secondary).padding(
                    .bottom, 10)
            } else if downloads.active != nil {
                ProgressView().controlSize(.small)
            }
            if !downloads.error.isEmpty {
                Label(downloads.error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).padding(.bottom, 10)
            }
        }.onAppear { if required || downloads.active != nil { expanded = true } }
    }
}
