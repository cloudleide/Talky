import SwiftUI

/// Corrects a past dictation and teaches Talky the changed words. This also
/// works for apps whose text fields Talky cannot read.
struct Correction: View {
    @ObservedObject var app: Talky
    let entry: Entry
    @State private var text: String
    /// Changes the user ticked or unticked, by their key. The others follow Talky's own judgement.
    @State private var chosen: [String: Bool] = [:]
    @Environment(\.dismiss) private var dismiss

    init(app: Talky, entry: Entry) {
        (self.app, self.entry) = (app, entry)
        _text = State(initialValue: entry.text)
    }

    var changes: [Term] {
        Lexicon.changes(from: Lexicon.words(entry.text), to: Lexicon.words(text)).pairs.map {
            Term(word: $0.word, heard: [$0.heard])
        }
    }

    func learns(_ term: Term) -> Bool { chosen[term.key] ?? (Lexicon.confidence(term.heard[0], term.word) > 0) }

    var body: some View {
        let changes = changes
        VStack(alignment: .leading, spacing: 8) {
            Text("Diktat korrigieren").type(21, .semibold, -0.5)
            Text("Ändere, was Talky falsch geschrieben hat. Die angehakten Schreibweisen gelten ab dem nächsten Diktat.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
            TextEditor(text: $text).font(.body).scrollContentBackground(.hidden).padding(.horizontal, 2).padding(.vertical, 6)
                .frame(height: 140)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
            if !changes.isEmpty {
                ScrollView {
                    VStack(alignment: .leading) {
                        ForEach(changes, id: \.key) { term in
                            Toggle(isOn: Binding(get: { learns(term) }, set: { chosen[term.key] = $0 })) {
                                Text(term.word + " ") + Text(tr("statt %@", term.heard[0])).foregroundStyle(.secondary)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: min(130, CGFloat(changes.count) * 26))
            }
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                // No default shortcut: Return starts a new line in the text.
                Button(tr(changes.contains(where: learns) ? "Sichern und lernen" : "Sichern"), action: save).buttonStyle(
                    .borderedProminent
                )
                .disabled(text == entry.text || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(.top, 10)
        }
        .padding(30).frame(width: 490)
    }

    func save() {
        app.correct(entry, to: text, learning: changes.filter(learns).map { ($0.heard[0], $0.word) })
        app.workspace?.stopFind()
        dismiss()
    }
}

/// Writes a new snippet or changes one.
struct SnippetEditor: View {
    @ObservedObject var app: Talky
    @State var snippet: Snippet
    @Environment(\.dismiss) private var dismiss
    var ready: Bool { !Format.keys(snippet.trigger).isEmpty && !snippet.text.isEmpty }

    var body: some View {
        let exists = app.snippets.contains { $0.id == snippet.id }
        VStack(alignment: .leading, spacing: 8) {
            Text(tr(exists ? "Textbaustein bearbeiten" : "Neuer Textbaustein")).type(21, .semibold, -0.5).padding(.bottom, 8)
            Text("Auslöser").foregroundStyle(.secondary)
            TextField("Auslöser", text: $snippet.trigger, prompt: Text("zum Beispiel: meine Signatur")).labelsHidden()
                .textFieldStyle(.roundedBorder)
            Text("Text").foregroundStyle(.secondary).padding(.top, 6)
            TextEditor(text: $snippet.text).font(.body).scrollContentBackground(.hidden).padding(.horizontal, 2).padding(
                .vertical, 6
            ).frame(height: 120)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }.keyboardShortcut(.cancelAction)
                // No default shortcut: Return starts a new line in the text.
                Button(tr(exists ? "Sichern" : "Hinzufügen"), action: save).buttonStyle(.borderedProminent).disabled(!ready)
            }.padding(.top, 10)
        }
        .controlSize(.large).padding(30).frame(width: 490)
    }

    func save() {
        var saved = snippet
        saved.trigger = saved.trigger.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = app.snippets.firstIndex(where: { $0.id == saved.id }) {
            app.snippets[index] = saved
        } else {
            app.snippets.insert(saved, at: 0)
        }
        app.workspace?.stopFind()
        dismiss()
    }
}
