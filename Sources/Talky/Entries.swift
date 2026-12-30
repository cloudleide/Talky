import SwiftUI

enum Editor: Identifiable {
    case correction(Entry), term(Term), snippet(Snippet)
    var id: UUID {
        switch self {
        case .correction(let entry): entry.id
        case .term(let term): term.id
        case .snippet(let snippet): snippet.id
        }
    }
}

struct Notice: Identifiable {
    let id = UUID()
    let text: String
    var undo: (() -> Void)?
}

struct LibraryRow: Identifiable {
    let source: Editor
    var id: UUID { source.id }
    let name: String
    let text: String
    var note = ""
}

extension Talky {
    var queryActive: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var visible: [LibraryRow] {
        let rows: [LibraryRow]
        switch page {
        case .history:
            let calendar = Calendar.current
            rows = history.map { item in
                let date = item.date
                let day =
                    calendar.isDateInToday(date)
                    ? tr("Heute") : calendar.isDateInYesterday(date) ? tr("Gestern") : date.formatted(date: .long, time: .omitted)
                return LibraryRow(
                    source: .correction(item), name: date.formatted(date: .omitted, time: .shortened), text: item.text, note: day)
            }
        case .terms:
            rows = terms.sorted { $0.word.localizedStandardCompare($1.word) == .orderedAscending }.map {
                LibraryRow(
                    source: .term($0), name: $0.word, text: $0.heard.joined(separator: ", "),
                    note: $0.learned ? tr("Gelernt") : "")
            }
        case .clips:
            rows = snippets.map { LibraryRow(source: .snippet($0), name: $0.trigger, text: $0.text) }
        }
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return filter.isEmpty ? rows : rows.filter { ($0.name + " " + $0.text).localizedStandardContains(filter) }
    }
    func beginNew() {
        switch page {
        case .history: toggle()
        case .terms: editor = .term(Term(word: ""))
        case .clips: editor = .snippet(Snippet(trigger: "", text: ""))
        }
    }
    func notify(_ text: String, undo: (() -> Void)? = nil) {
        let next = Notice(text: tr(text), undo: undo)
        notice = next
        let id = next.id
        DispatchQueue.main.asyncAfter(deadline: .now() + (undo == nil ? 1.65 : 6)) { [weak self] in
            if self?.notice?.id == id { self?.notice = nil }
        }
    }
    func copyRow(_ text: String) { notify(copy(text) ? "Kopiert" : "Kopieren fehlgeschlagen") }

    private func remove<Item: Identifiable>(_ item: Item, from key: ReferenceWritableKeyPath<Talky, [Item]>, notice: String)
    where Item.ID == UUID {
        guard let i = self[keyPath: key].firstIndex(where: { $0.id == item.id }) else { return }
        self[keyPath: key].remove(at: i)
        notify(notice) { [weak self] in
            guard let self, !self[keyPath: key].contains(where: { $0.id == item.id }) else { return }
            self[keyPath: key].insert(item, at: min(i, self[keyPath: key].count))
            if self.history.count > 30 { self.history = Array(self.history.prefix(30)) }
        }
    }
    func remove(_ row: LibraryRow) {
        switch row.source {
        case .correction(let entry): remove(entry, from: \.history, notice: "Diktat gelöscht")
        case .term(let term): remove(term, from: \.terms, notice: "Wort entfernt")
        case .snippet(let snippet): remove(snippet, from: \.snippets, notice: "Baustein gelöscht")
        }
    }
}

struct WordEditor: View {
    @ObservedObject var app: Talky
    @State var term: Term
    @Environment(\.dismiss) var dismiss
    var existing: Bool { app.terms.contains { $0.id == term.id } }
    var name: String { term.word.trimmingCharacters(in: .whitespacesAndNewlines) }
    var duplicate: Bool { app.terms.contains { $0.id != term.id && $0.word == name } }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(tr(existing ? "Wort bearbeiten" : "Neues Wort")).type(21, .semibold, -0.5)
            VStack(alignment: .leading, spacing: 8) {
                Text("Richtige Schreibweise").font(.headline)
                TextField("Wort oder Name", text: $term.word)
                if duplicate { Text("Dieser Eintrag ist schon vorhanden.").foregroundStyle(.red).font(.callout) }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Bisherige Schreibweisen").font(.headline)
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(term.heard.indices, id: \.self) { i in
                            HStack {
                                TextField(
                                    "Optional",
                                    text: Binding(
                                        get: { term.heard.indices.contains(i) ? term.heard[i] : "" },
                                        set: { if term.heard.indices.contains(i) { term.heard[i] = $0 } }))
                                if term.heard.count > 1 {
                                    Button {
                                        term.heard.remove(at: i)
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }.buttonStyle(.plain).accessibilityLabel("Entfernen")
                                }
                            }
                        }
                    }.padding(4)
                }.frame(height: min(174, CGFloat(term.heard.count) * 42 + 8))
                Button("Schreibweise hinzufügen", systemImage: "plus") { term.heard.append("") }.buttonStyle(.link)
            }
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr(existing ? "Sichern" : "Hinzufügen"), action: save).keyboardShortcut(.defaultAction).disabled(
                    name.isEmpty || duplicate)
            }
        }.controlSize(.large).textFieldStyle(.roundedBorder).padding(30).frame(width: 490)
            .onAppear { if term.heard.isEmpty { term.heard = [""] } }
    }
    func save() {
        var saved = term
        saved.word = name
        saved.heard = []
        var others = app.terms.filter { $0.id != saved.id }
        others.insert(saved, at: 0)
        for heard in term.heard { others = others.adding(name, heard: heard) }
        app.terms = others
        app.workspace?.stopFind()
        dismiss()
    }
}
