import Cocoa

/// A word Talky should spell this way, with the spellings it replaces.
struct Term: Codable, Identifiable {
    var id = UUID()
    var word: String
    var heard: [String] = []
    var learned = false
    var key: String { heard.joined(separator: "|") + "→" + word }
}

/// A pasted dictation that is watched for corrections.
final class Watch {
    /// The field's words when the dictation arrived, and where the dictation sits among them.
    let before: [String]
    let range: Range<Int>
    let field: AXUIElement
    let pid: pid_t
    let started = Date()
    var observer: AXObserver?
    /// The words last read, and when they last differed from the read before.
    var seen: [String]
    var changed = Date()
    var changes: [(heard: String, word: String)] = []
    /// What this watch has taught or suggested so far, by the spelling it replaces.
    var taught: [String: Term] = [:]
    init(before: [String], range: Range<Int>, field: AXUIElement, pid: pid_t) {
        (self.before, self.range, self.field, self.pid, seen) = (before, range, field, pid, before)
    }
}

enum Lexicon {
    static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }
    static func bare(_ word: String) -> String { word.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }

    // MARK: Correcting

    /// Applies the dictionary: known mishearings first, then near misses of single words.
    static func correct(_ text: String, with terms: [Term]) -> String {
        var text = text
        for term in terms {
            for heard in term.heard {
                let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: heard) + "(?![\\p{L}\\p{N}])"
                text = text.replacingOccurrences(of: pattern, with: NSRegularExpression.escapedTemplate(for: term.word), options: [.regularExpression, .caseInsensitive])
            }
        }
        let single = terms.map(\.word).filter { !$0.contains(" ") }
        guard !single.isEmpty else { return text }
        return text.split(separator: " ", omittingEmptySubsequences: false).map { token in
            let word = bare(String(token))
            guard word.count >= 4, let match = single.first(where: { resembles(word, $0) }) else { return String(token) }
            return token.replacingOccurrences(of: word, with: match)
        }.joined(separator: " ")
    }

    /// True when `word` is a miscased or slightly misspelled `term` and no real word itself.
    static func resembles(_ word: String, _ term: String) -> Bool {
        let (a, b) = (word.lowercased(), term.lowercased())
        if a == b { return word != term && term != b }
        return a.first == b.first && distance(a, b) <= (b.count >= 8 ? 2 : 1) && !known(word)
    }

    /// An ordinary German or English word. Words the user taught macOS count as names.
    static func known(_ word: String) -> Bool {
        !NSSpellChecker.shared.hasLearnedWord(word) && ["de", "en"].contains {
            NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0, language: $0, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
        }
    }

    /// Levenshtein distance.
    static func distance(_ a: String, _ b: String) -> Int {
        let (a, b) = (Array(a), Array(b))
        var row = Array(0...b.count)
        for i in a.indices {
            var diagonal = row[0]
            row[0] = i + 1
            for j in b.indices {
                let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (a[i] == b[j] ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = next
            }
        }
        return row[b.count]
    }

    // MARK: Learning

    /// Short word runs that differ between a dictation and its edited version,
    /// and how many words stayed. Text typed after the dictation is ignored.
    static func changes(from old: [String], to new: [String]) -> (pairs: [(heard: String, word: String)], kept: Int) {
        guard !old.isEmpty, old.count <= 300 else { return ([], 0) }
        let new = Array(new.prefix(old.count + 30))
        // Longest common subsequence of the two suffixes starting at i and j.
        var common = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in old.indices.reversed() {
            for j in new.indices.reversed() {
                common[i][j] = old[i] == new[j] ? common[i + 1][j + 1] + 1 : max(common[i + 1][j], common[i][j + 1])
            }
        }
        var pairs: [(heard: String, word: String)] = []
        var (removed, added, kept, i, j) = ([String](), [String](), 0, 0, 0)
        func flush() {
            let (heard, word) = (bare(removed.joined(separator: " ")), bare(added.joined(separator: " ")))
            if (1...3).contains(removed.count), (1...3).contains(added.count), heard != word { pairs.append((heard, word)) }
            (removed, added) = ([], [])
        }
        while i < old.count, j < new.count {
            if old[i] == new[j] {
                flush()
                (kept, i, j) = (kept + 1, i + 1, j + 1)
            } else if common[i + 1][j] >= common[i][j + 1] {
                removed.append(old[i])
                i += 1
            } else {
                added.append(new[j])
                j += 1
            }
        }
        // The end of the dictation changed. Whatever follows may be new typing,
        // so take the few words that come closest to what was removed.
        removed += old[i...]
        let (rest, target) = (added + new[j...], bare(removed.joined(separator: " ")).lowercased())
        func gap(_ count: Int) -> Int { distance(target, bare(rest.prefix(count).joined(separator: " ")).lowercased()) }
        added = Array(rest.prefix((1...3).min { gap($0) < gap($1) } ?? 0))
        flush()
        return (pairs, kept)
    }

    /// How sure a change is the spelling fix of a name or term: 0 is a rewording
    /// like "ihm" to "ihn", 1 is worth suggesting, 2 can be learned without asking.
    static func confidence(_ heard: String, _ word: String) -> Int {
        let (a, b) = (heard.lowercased(), word.lowercased())
        guard heard != word, word.count >= 3 else { return 0 }
        let (odd, name) = (!words(heard).contains(where: known), !words(word).contains(where: known))
        // Only the casing changed: a name, unless it is an ordinary word at the start of a sentence.
        if a == b { return name ? 2 : 0 }
        // Nonsense that became a name.
        guard distance(a, b) * 2 <= max(a.count, b.count) else { return odd && name ? 2 : 0 }
        // A near miss that is a name, or at least capitalised.
        return odd || name ? 2 : word != b ? 1 : 0
    }

    // MARK: Finding the dictation in a field

    /// Apps restyle quotes and dashes as text is pasted.
    static func fold(_ word: String) -> String {
        String(word.map { "“”„‟«»".contains($0) ? "\"" : "‘’‚‛".contains($0) ? "'" : "–—".contains($0) ? "-" : $0 })
    }

    /// Where a dictation sits among the words of a field, looking from the end.
    /// Its first and last word may have joined the text around them, and one
    /// word in five may differ, because apps reformat what is pasted.
    static func locate(_ dictation: [String], in field: [String]) -> Range<Int>? {
        let (wanted, held, count) = (dictation.map(fold), field.map(fold), dictation.count)
        guard (1...300).contains(count), field.count >= count else { return nil }
        var best = (start: 0, hits: 0)
        for start in stride(from: field.count - count, through: max(0, field.count - count - 2000), by: -1) {
            let hits = (0..<count).filter { index in
                let (word, here) = (wanted[index], held[start + index])
                return here == word || (index == 0 && here.hasSuffix(word)) || (index == count - 1 && here.hasPrefix(word))
            }.count
            if hits == count { return start..<start + count }
            if hits > best.hits { best = (start, hits) }
        }
        return best.hits * 5 >= count * 4 && count >= 5 ? best.start..<best.start + count : nil
    }

    /// The words a field had at `range` and the words that stand there now.
    /// Edits before the dictation move it, edits after it are left out.
    static func region(_ range: Range<Int>, from before: [String], to now: [String]) -> (old: [String], new: [String]) {
        let shortest = min(before.count, now.count)
        var (head, tail) = (0, 0)
        while head < shortest, before[head] == now[head] { head += 1 }
        while tail < shortest - head, before[before.count - 1 - tail] == now[now.count - 1 - tail] { tail += 1 }
        // Everything between `head` and `end` was edited.
        let (end, shift) = (before.count - tail, now.count - before.count)
        let from = end <= range.lowerBound || head >= range.lowerBound ? range.lowerBound : head
        let start = end <= range.lowerBound ? from + shift : from
        let stop = head >= range.upperBound ? range.upperBound : end <= range.upperBound ? range.upperBound + shift : now.count - tail
        let last = min(now.count, max(start, stop))
        return (Array(before[from..<range.upperBound]), Array(now[min(start, last)..<last]))
    }

    // MARK: Reading the text field

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// The focused text field, unless it holds a password.
    static func focusedField() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        guard let focused = attribute(system, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let field = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.3)
        return attribute(field, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole ? nil : field
    }

    /// The text of a field. Web content often has no value and answers by range instead.
    static func value(of field: AXUIElement) -> String? {
        var text = attribute(field, kAXValueAttribute) as? String
        if text == nil, let count = attribute(field, kAXNumberOfCharactersAttribute) as? Int, (1...20_000).contains(count) {
            var (range, value) = (CFRange(location: 0, length: count), CFTypeRef?.none)
            if let all = AXValueCreate(.cfRange, &range), AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString, all, &value) == .success {
                text = value as? String
            }
        }
        guard let text, text.utf16.count <= 20_000 else { return nil }
        return text
    }

    /// Chromium and Electron apps describe their text fields only once asked.
    /// Electron has its own switch. Chromium uses the one screen readers set.
    static func wake(_ pid: pid_t, fully: Bool) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(app, (fully ? "AXEnhancedUserInterface" : "AXManualAccessibility") as CFString, kCFBooleanTrue)
    }
}

extension [Term] {
    /// Adds a word, or another mishearing of a word that is already listed.
    func adding(_ word: String, heard: String = "", learned: Bool = false) -> [Term] {
        let word = word.trimmingCharacters(in: .whitespacesAndNewlines)
        let heard = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return self }
        func same(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }
        var term = first { $0.word == word } ?? Term(word: word, learned: learned)
        let taken = term.heard.contains { same($0, heard) } || contains { $0.word != word && same($0.word, heard) }
        if !heard.isEmpty, heard != word, !taken { term.heard.append(heard) }
        return [term] + filter { $0.id != term.id }
    }
}

extension Talky {
    /// A correction is judged once the field has been left alone for this long.
    static let quiet = 2.0

    /// Watches the field a dictation was pasted into. If the user fixes a word
    /// there, Talky learns or suggests the spelling. The text is only held in memory.
    func observe(_ text: String, in target: NSRunningApplication, attempt: Int = 0) {
        if attempt == 0 { finishLearning() }
        guard learn, AXIsProcessTrusted() else { return }
        let pid = target.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(attempt) * 0.4) {
            guard self.watch == nil, !self.recording, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
            let field = Lexicon.focusedField()
            let words = field.flatMap(Lexicon.value).map(Lexicon.words) ?? []
            guard let field, let range = Lexicon.locate(Lexicon.words(text), in: words) else {
                // The paste may not have arrived yet, or the app has not described its fields.
                guard attempt < 3 else { return }
                if attempt > 0 { Lexicon.wake(pid, fully: attempt == 2) }
                self.observe(text, in: target, attempt: attempt + 1)
                return
            }
            let watch = Watch(before: words, range: range, field: field, pid: pid)
            self.watch = watch
            self.listen(to: watch)
            self.watcher = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.pollLearning() }
        }
    }

    /// Asks the app to report edits, so a correction is seen as it happens. Not every app does.
    private func listen(to watch: Watch) {
        var observer: AXObserver?
        let changed: AXObserverCallback = { _, _, _, app in
            if let app { Unmanaged<Talky>.fromOpaque(app).takeUnretainedValue().pollLearning() }
        }
        guard AXObserverCreate(watch.pid, changed, &observer) == .success, let observer else { return }
        AXObserverAddNotification(observer, watch.field, kAXValueChangedNotification as CFString, Unmanaged.passUnretained(self).toOpaque())
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        watch.observer = observer
    }

    fileprivate func pollLearning() {
        guard let watch, watch.started.timeIntervalSinceNow > -90,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == watch.pid else { finishLearning(); return }
        guard let now = Lexicon.value(of: watch.field).map(Lexicon.words) else { return }
        if now != watch.seen {
            (watch.seen, watch.changed) = (now, Date())
            let region = Lexicon.region(watch.range, from: watch.before, to: now)
            let result = Lexicon.changes(from: region.old, to: region.new)
            // A sent or cleared field no longer holds the dictation. Keep the last state that did.
            if result.kept * 2 >= region.old.count { watch.changes = result.pairs }
        } else if watch.changed.timeIntervalSinceNow <= -Self.quiet {
            teach(from: watch)
        }
    }

    func finishLearning() {
        watcher?.invalidate()
        guard let watch else { return }
        (self.watch, watcher) = (nil, nil)
        if let observer = watch.observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        teach(from: watch)
    }

    /// Brings the dictionary in line with the corrections in the field. A word
    /// that was judged while half typed is taken back once the rest follows.
    private func teach(from watch: Watch) {
        let wanted = watch.changes.compactMap { change -> (term: Term, sure: Bool)? in
            let confidence = Lexicon.confidence(change.heard, change.word)
            return confidence > 0 ? (Term(word: change.word, heard: [change.heard], learned: true), confidence > 1) : nil
        }
        for (heard, term) in watch.taught where !wanted.contains(where: { $0.term.key == term.key }) {
            forget(term, forGood: false)
            watch.taught[heard] = nil
        }
        for (term, sure) in wanted where watch.taught[term.heard[0]] == nil {
            let listed = (terms + suggestions).contains { $0.word == term.word && $0.heard.contains(term.heard[0]) }
            guard !listed, !dismissed.contains(term.key) else { continue }
            watch.taught[term.heard[0]] = term
            if auto && sure { learned(term) } else { suggestions.insert(term, at: 0); flash(tr("Vorschlag: %@", term.word)) }
        }
    }

    /// Adds a learned spelling and offers to take it back.
    private func learned(_ term: Term) {
        terms = terms.adding(term.word, heard: term.heard[0], learned: true)
        forgetting?.cancel()
        recent = term
        let work = DispatchWorkItem { [weak self] in self?.recent = nil }
        forgetting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 600, execute: work)
        flash(tr("Gelernt: %@", term.word), undo: true)
    }

    /// Removes a learned spelling or a suggestion. `forGood` keeps Talky from learning it again.
    func forget(_ term: Term, forGood: Bool = true) {
        suggestions.removeAll { $0.key == term.key }
        terms = terms.compactMap { listed in
            guard listed.word == term.word, listed.heard.contains(term.heard[0]) else { return listed }
            var listed = listed
            listed.heard.removeAll { $0 == term.heard[0] }
            return listed.heard.isEmpty && listed.learned ? nil : listed
        }
        if forGood, !dismissed.contains(term.key) { dismissed.append(term.key) }
        if recent?.key == term.key { recent = nil }
    }

    @objc func undoLearning() {
        guard let recent else { return }
        forget(recent)
        flash(tr("Vergessen: %@", recent.word))
    }

    /// Accepts a suggestion into the dictionary, or drops it for good.
    func resolve(_ term: Term, accept: Bool) {
        suggestions.removeAll { $0.id == term.id }
        if accept { terms = terms.adding(term.word, heard: term.heard[0], learned: true) } else { dismissed.append(term.key) }
    }

    /// Takes the changes the user made to a past dictation in Talky's own window.
    func correct(_ entry: Entry, to text: String, learning pairs: [(heard: String, word: String)]) {
        for pair in pairs { terms = terms.adding(pair.word, heard: pair.heard, learned: true) }
        if last == entry.text { last = text }
        if let index = history.firstIndex(where: { $0.id == entry.id }) { history[index].text = text }
    }
}
