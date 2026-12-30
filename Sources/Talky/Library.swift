import SwiftUI

struct ActionIcon: View {
    let name: String, tip: String
    var colors: Palette
    var work: () -> Void
    @State private var hovered = false
    var body: some View {
        Button(action: work) {
            Image(systemName: name).font(.system(size: 15.5, weight: .regular))
                .foregroundStyle(hovered ? colors.accent : colors.secondary)
                .frame(width: 30, height: 30).background(
                    hovered ? colors.accent.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8)
                )
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.help(tr(tip)).accessibilityLabel(tr(tip))
    }
}
struct EntryRow: View {
    @ObservedObject var store: Talky
    let row: LibraryRow
    let c: Palette
    @State private var hover = false
    @FocusState private var focused: Bool
    @State private var expanded = false
    @State private var naturalHeight: CGFloat = 0
    @State private var limitedHeight: CGFloat = 0
    var words: Bool { store.page == .terms }
    var history: Bool { store.page == .history }
    var plain: String { words ? row.name : row.text }
    var editName: String { tr(history ? "Diktat korrigieren" : words ? "Wort bearbeiten" : "Baustein bearbeiten") }
    func edit() { store.editor = row.source }
    @ViewBuilder var menuItems: some View {
        Button("Kopieren", systemImage: "doc.on.doc") { store.copyRow(plain) }
        Button(editName, systemImage: "pencil") { edit() }
        Divider()
        Button("Löschen", systemImage: "trash", role: .destructive) { store.remove(row) }
    }
    var fullText: some View {
        Text(row.text).type(history ? 16.5 : 15.5, .regular, -0.18).lineSpacing(5)
            .foregroundStyle(history ? c.ink : c.secondary)
    }
    var body: some View {
        HStack(alignment: words ? .center : .top, spacing: 16) {
            if history {
                Text(row.name).font(.system(size: 13.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(c.faint)
                    .lineLimit(1).minimumScaleFactor(0.78).frame(width: 68, alignment: .leading).padding(.top, 3)
            } else if !words {
                Image(systemName: "text.quote").font(.system(size: 18, weight: .medium)).foregroundStyle(
                    c.accent
                )
                .frame(width: 28, alignment: .leading).padding(.top, 3)
            }
            if words {
                Text(row.name).type(16.5, .medium, -0.28).lineLimit(1).frame(
                    width: 166, alignment: .leading
                ).help(row.name)
                Text(row.text.isEmpty ? "" : tr("statt %@", row.text)).type(14).foregroundStyle(c.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !row.note.isEmpty { Text(row.note).type(13).foregroundStyle(c.faint) }
            } else {
                VStack(alignment: .leading, spacing: history ? 5 : 8) {
                    if !history { Text(row.name).type(17, .medium, -0.32) }
                    fullText.lineLimit(expanded ? nil : 4).fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            limitedHeight = $0
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(alignment: .topLeading) {
                            fullText.lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                                .hidden().accessibilityHidden(true)
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.size.height
                                } action: {
                                    naturalHeight = $0
                                }
                        }
                    if expanded || naturalHeight > limitedHeight + 0.5 {
                        Button(expanded ? "Weniger" : "Mehr") { expanded.toggle() }.buttonStyle(.plain)
                            .foregroundStyle(c.accent).type(13, .medium)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 4) {
                if !words {
                    ActionIcon(name: "doc.on.doc", tip: "Kopieren", colors: c) { store.copyRow(plain) }
                }
                Menu {
                    menuItems
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(c.secondary)
                        .frame(width: 23, height: 30).contentShape(Rectangle())
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(
                    "Weitere Aktionen")
            }.focused($focused).opacity(hover || focused ? 1 : 0).padding(.top, words ? 0 : -4)
        }.padding(.vertical, words ? 14 : (history ? 20 : 22))
            .padding(.horizontal, 12).background(
                hover ? c.ink.opacity(0.035) : Color.clear, in: RoundedRectangle(cornerRadius: 11)
            )
            .contentShape(Rectangle()).onHover { hover = $0 }.onTapGesture(count: 2, perform: edit)
            .contextMenu { menuItems }.accessibilityElement(children: .contain)
            .accessibilityAction(named: "Kopieren") { store.copyRow(plain) }
            .accessibilityAction(named: Text(editName)) { edit() }
            .padding(.horizontal, -12)
    }
}
struct Workbench: View {
    @ObservedObject var s: Talky
    @Environment(\.colorScheme) var scheme
    var c: Palette { Palette(dark: scheme == .dark) }
    var history: Bool { s.page == .history }
    var words: Bool { s.page == .terms }
    var hidden: Bool { history && !s.historyVisible }
    func groupTitle(_ label: String) -> some View {
        Text(label).type(19, .semibold, -0.42).foregroundStyle(c.ink).frame(
            maxWidth: .infinity, alignment: .leading)
    }
    var emptyView: some View {
        VStack(spacing: 12) {
            Image(systemName: s.queryActive ? "magnifyingglass" : s.page.icon).font(
                .system(size: 33, weight: .regular)
            ).foregroundStyle(c.accent)
            Text(
                s.queryActive
                    ? "Keine Treffer"
                    : history
                        ? (s.remember ? "Noch keine Diktate" : "Verlauf ist aus")
                        : words ? "Noch keine Wörter" : "Noch keine Bausteine"
            ).type(20, .semibold, -0.5)
            if s.queryActive {
                Text("Versuche einen anderen Suchbegriff.").foregroundStyle(c.secondary)
            } else if history {
                Text(
                    s.remember
                        ? "Dein erstes Diktat erscheint hier." : "Neue Diktate werden nicht gespeichert."
                ).foregroundStyle(c.secondary)
                if s.remember {
                    Button("Diktieren üben") { s.openPractice() }.controlSize(.large).padding(.top, 6)
                }
            } else {
                Button(s.page.action) { s.beginNew() }.controlSize(.large)
            }
        }.frame(maxWidth: .infinity).padding(.vertical, 74)
    }
    var title: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 9) {
                Text(s.page.name).type(30, .semibold, -0.85)
                Text(
                    words
                        ? "Namen und Begriffe, wie du sie schreibst." : "Gesprochene Kürzel für häufige Texte."
                ).type(15).foregroundStyle(c.secondary)
            }
            Spacer()
            Button {
                s.beginNew()
            } label: {
                Label(s.page.action, systemImage: "plus")
            }
            .buttonStyle(PrimaryAction())
        }.frame(height: 132)
    }
    var candidates: some View {
        VStack(alignment: .leading, spacing: 12) {
            groupTitle(tr(s.suggestions.count == 1 ? "Vorschlag" : "Vorschläge"))
            ForEach(s.suggestions) { candidate in
                HStack(spacing: 12) {
                    Image(systemName: "character.book.closed").font(.system(size: 17)).foregroundStyle(
                        c.accent)
                    Text(candidate.heard.joined(separator: ", ")).type(16).foregroundStyle(c.secondary).lineLimit(1).help(
                        candidate.heard.joined(separator: ", "))
                    Image(systemName: "arrow.right").font(.system(size: 12)).foregroundStyle(c.faint)
                    Text(candidate.word).type(16, .semibold).lineLimit(1).help(candidate.word)
                    Spacer()
                    Button("Übernehmen") { s.resolve(candidate, accept: true) }.controlSize(.regular)
                    ActionIcon(name: "xmark", tip: "Vorschlag verwerfen", colors: c) { s.resolve(candidate, accept: false) }
                }.padding(.leading, 16).padding(.trailing, 10).frame(height: 58).background(
                    c.surface, in: RoundedRectangle(cornerRadius: 13))
            }
        }.padding(.bottom, 34)
    }
    @ViewBuilder var content: some View {
        if hidden {
            VStack(spacing: 14) {
                Image(systemName: "eye.slash").font(.system(size: 28)).foregroundStyle(c.secondary)
                Text("Verlauf ausgeblendet").type(19, .semibold)
                Button("Diktate anzeigen") { s.historyVisible = true }
            }.frame(maxWidth: .infinity).padding(.top, 66)
        } else {
            let items = s.visible
            let showSuggestions = words && !s.suggestions.isEmpty && !s.queryActive
            if showSuggestions { candidates }
            if items.isEmpty && !showSuggestions {
                emptyView
            } else if !items.isEmpty {
                let days = items.map(\.note).reduce(into: [String]()) {
                    if !$0.contains($1) { $0.append($1) }
                }
                let sections =
                    history && !s.queryActive
                    ? days : [tr(s.queryActive ? "Suchergebnisse" : words ? "Meine Wörter" : "Meine Bausteine")]
                ForEach(sections, id: \.self) { section in
                    let rows = history && !s.queryActive ? items.filter { $0.note == section } : items
                    VStack(alignment: .leading, spacing: 0) {
                        if history || words || s.queryActive {
                            groupTitle(section).padding(.bottom, 6)
                        }
                        ForEach(rows) { item in
                            EntryRow(store: s, row: item, c: c)
                            if item.id != rows.last?.id {
                                Rectangle().fill(c.rule).frame(height: 0.65).padding(.leading, history ? 84 : 0)
                            }
                        }
                    }.padding(.bottom, 28)
                }
            }
        }
    }
    var body: some View {
        GeometryReader { geo in
            let col = min(716.0, geo.size.width - max(98.0, geo.size.width * 0.185))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if history && !s.queryActive {
                        VoiceHeader(store: s, colors: c).padding(.top, 19).padding(.bottom, 26)
                    } else if !history && !s.queryActive {
                        title.padding(.top, 12).padding(.bottom, 16)
                    } else {
                        Color.clear.frame(height: 47)
                    }
                    content
                }.frame(width: col, alignment: .leading).padding(.bottom, 45).frame(maxWidth: .infinity)
            }.id(s.page.name + s.query).scrollIndicators(.automatic)
        }.background(c.base).foregroundStyle(c.ink).tint(c.accent)
            .overlay(alignment: .bottom) {
                if let notice = s.notice {
                    HStack(spacing: 15) {
                        Label(notice.text, systemImage: "checkmark").font(.system(size: 13, weight: .medium))
                        if let undo = notice.undo {
                            Button("Rückgängig") {
                                undo()
                                s.notice = nil
                            }.buttonStyle(.plain).foregroundStyle(c.accent)
                        }
                    }.padding(.horizontal, 21).frame(height: 42).background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.08), radius: 12, y: 4).padding(.bottom, 19)
                }
            }
            .onExitCommand { s.workspace?.stopFind() }
            .sheet(item: $s.editor) { editor in
                switch editor {
                case .correction(let entry): Correction(app: s, entry: entry)
                case .term(let term): WordEditor(app: s, term: term)
                case .snippet(let snippet): SnippetEditor(app: s, snippet: snippet)
                }
            }
    }
}

struct PrimaryAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16).frame(height: 34).foregroundStyle(.white)
            .background(Color(rgb: 0x3559DD), in: Capsule())
            .brightness(configuration.isPressed ? -0.07 : 0)
    }
}
