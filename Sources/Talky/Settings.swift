import AppKit
import SwiftUI

@MainActor final class SettingsRoute: ObservableObject {
    let s: Talky
    weak var window: NSWindow?
    @Published var query = ""
    @Published var focusRequest = 0

    init(_ store: Talky) { s = store }
    var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    func matches(_ text: String) -> Bool {
        search.split(whereSeparator: \.isWhitespace).allSatisfy { part in
            text.range(of: part, options: [.caseInsensitive, .diacriticInsensitive], locale: .current) != nil
        }
    }
    func matches(in page: PrefID) -> [Setting] {
        page.options.filter { item in
            matches([page.groupTitle, item.rawValue, tr(item.rawValue), item.keywords(self)].joined(separator: " "))
        }
    }
    var results: [PrefID] { PrefID.allCases.filter { !matches(in: $0).isEmpty } }
    func find() {
        if s.prefPage != .general { select(.general) }
        focusRequest += 1
    }
    func select(_ page: PrefID) {
        if page != .audio && s.testing { s.cancel() }
        window?.makeFirstResponder(nil)
        query = ""
        s.prefPage = page
        window?.title = page.name
    }
    func back() {
        if !query.isEmpty || s.prefPage != .general { select(.general) } else { window?.performClose(nil) }
    }
}
@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    let win: NSWindow
    let route: SettingsRoute
    init(_ store: Talky) {
        route = SettingsRoute(store)
        win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 690),
            styleMask: [.titled, .miniaturizable, .closable, .resizable], backing: .buffered, defer: false)
        super.init()
        win.delegate = self
        win.isReleasedWhenClosed = false
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.titlebarSeparatorStyle = .none
        win.minSize = NSSize(width: 660, height: 500)
        win.backgroundColor = NSColor(name: nil) { app in
            NSColor(Palette(dark: app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua).base)
        }
        route.window = win
        let host = NSHostingView(rootView: Preferences(s: store, route: route))
        host.sizingOptions = []
        win.contentView = host
        win.setFrame(NSRect(x: 0, y: 0, width: 780, height: 690), display: true)
        win.center()
        display(.general)
    }
    func display(_ page: PrefID) {
        route.select(page)
    }
    func windowWillClose(_ notification: Notification) { route.select(.general) }
}

struct SettingHit: ButtonStyle {
    let c: Palette
    @State private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).background(
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(
                c.ink.opacity(configuration.isPressed ? 0.075 : hovered ? 0.038 : 0)
            )
            .padding(.horizontal, -12)
        ).onHover { hovered = $0 }
    }
}

struct SettingSwitch: ToggleStyle {
    let c: Palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 18) {
                configuration.label
                Spacer(minLength: 0)
                Capsule().fill(
                    configuration.isOn ? Color(rgb: c.dark ? 0x5478F4 : 0x375CE7) : c.ink.opacity(c.dark ? 0.26 : 0.18)
                )
                .frame(width: 37, height: 22)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.13), radius: 1.75, y: 0.8)
                        .frame(width: 18, height: 18).padding(2)
                }.animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: configuration.isOn)
            }.frame(minHeight: 51)
        }.buttonStyle(SettingHit(c: c)).accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

struct Preferences: View {
    @ObservedObject var s: Talky
    @ObservedObject var route: SettingsRoute
    @Environment(\.colorScheme) var scheme
    @FocusState var searchFocus: Bool
    var c: Palette { Palette(dark: scheme == .dark) }
    var body: some View {
        GeometryReader { geo in
            let column = min(676.0, geo.size.width * 0.832)
            VStack(spacing: 0) {
                header.frame(width: column)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        switch s.prefPage {
                        case .general: home
                        case .audio: microphone
                        case .language: language
                        case .style: style
                        case .privacy: privacy
                        }
                    }.frame(width: column, alignment: .leading).padding(.bottom, 32).frame(maxWidth: .infinity)
                }.scrollIndicators(.automatic).id(s.prefPage.name + route.search)
            }
        }.background(c.base).foregroundStyle(c.ink).tint(c.accent)
            .onExitCommand { if searchFocus && route.query.isEmpty { searchFocus = false } else { route.back() } }
            .onChange(of: route.focusRequest) { _, _ in searchFocus = true }
            .onChange(of: s.prefPage) { _, new in if new != .general { searchFocus = false } }
            .onChange(of: route.query) { _, _ in if s.prefPage == .general && s.testing { s.cancel() } }
    }
    @ViewBuilder var header: some View {
        if s.prefPage == .general {
            HStack(alignment: .center) {
                Text(s.prefPage.name).type(30, .semibold, -0.85).accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").type(14, .medium)
                    TextField("Suchen", text: $route.query).textFieldStyle(.plain)
                        .type(14).foregroundStyle(c.ink).focused($searchFocus).accessibilityLabel("Einstellungen suchen")
                        .onSubmit {
                            if !route.search.isEmpty, let page = route.results.first, page != .general { route.select(page) }
                        }
                    if !route.query.isEmpty {
                        Button {
                            route.query = ""; searchFocus = false
                        } label: {
                            Image(systemName: "xmark.circle.fill").type(14)
                        }
                        .buttonStyle(.plain).accessibilityLabel("Suche löschen")
                    } else if !searchFocus {
                        Text("⌘F").type(12, .medium)
                    }
                }.padding(.horizontal, 12).frame(width: 196, height: 35)
                    .foregroundStyle(c.secondary)
                    .background(c.ink.opacity(0.043), in: Capsule())
                    .overlay(Capsule().strokeBorder(searchFocus ? c.accent : c.rule, lineWidth: searchFocus ? 1.6 : 0.6))
            }.padding(.top, 30).padding(.bottom, 13)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                Button {
                    route.select(.general)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").type(12, .semibold); Text("Einstellungen").type(14, .medium)
                    }
                    .foregroundStyle(c.accent).frame(height: 24).contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut("[", modifiers: .command)
                Text(s.prefPage.name).type(30, .semibold, -0.85).accessibilityAddTraits(.isHeader)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10).padding(.bottom, 14)
        }
    }
    func rule(_ leading: CGFloat = 0) -> some View {
        Rectangle().fill(c.rule).frame(height: 0.7).padding(.leading, leading).accessibilityHidden(true)
    }
    func section(_ title: String) -> some View {
        Text(tr(title)).type(19, .semibold, -0.42).accessibilityAddTraits(.isHeader).padding(.bottom, 7)
    }
    func label(_ name: String, _ info: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tr(name)).type(16, .regular, -0.16).foregroundStyle(c.ink)
            if let info {
                Text(tr(info)).type(13.5).foregroundStyle(c.secondary).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
        }.multilineTextAlignment(.leading).padding(.vertical, info == nil ? 0 : 13)
    }
    func toggle(_ name: String, _ state: Binding<Bool>, _ info: String? = nil) -> some View {
        Toggle(isOn: state) { label(name, info) }.toggleStyle(SettingSwitch(c: c))
    }
    func summary(_ page: PrefID) -> String {
        switch page {
        case .general: return ""
        case .audio: return s.input.isEmpty ? tr("Systemstandard") : s.inputName
        case .language: return s.languageName + " · " + s.modelName
        case .style: return s.style.name
        case .privacy: return tr(s.remember ? "Verlauf aktiv" : "Verlauf aus")
        }
    }
    func destination(_ page: PrefID) -> some View {
        Button {
            route.select(page)
        } label: {
            HStack(spacing: 15) {
                Image(systemName: page.icon).font(.system(size: 19, weight: .medium)).foregroundStyle(c.accent)
                    .frame(width: 24).accessibilityHidden(true)
                Text(page.name).type(16.5, .medium, -0.26)
                Spacer(minLength: 6)
                Text(summary(page)).type(15).foregroundStyle(c.secondary).lineLimit(1)
                Image(systemName: "chevron.right").type(13, .semibold).foregroundStyle(c.secondary).accessibilityHidden(true)
            }.frame(minHeight: 56)
        }.buttonStyle(SettingHit(c: c))
    }
    var intro: some View {
        HStack(spacing: 22) {
            ZStack {
                VoiceMark(dark: c.dark, active: false, phase: 0.42).frame(width: 176, height: 108)
                Keycap(dark: c.dark, held: false).scaleEffect(0.65)
            }.frame(width: 176, height: 108).contentShape(Rectangle()).onTapGesture { s.openPractice() }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text("Mit fn diktieren").type(19, .semibold, -0.42)
                Text("Halten und sprechen. Zweimal tippen, um freihändig zu diktieren.").type(14).lineSpacing(3).foregroundStyle(
                    c.secondary
                ).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Button {
                s.openPractice()
            } label: {
                Label("Ausprobieren", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryAction()).fixedSize()
        }.padding(.top, 6).padding(.bottom, 8)
    }
    @ViewBuilder var home: some View {
        if !route.search.isEmpty {
            results
        } else {
            intro
            ForEach(PrefID.details, id: \.self) { page in
                destination(page)
                if page != PrefID.details.last { rule(39) }
            }
            section("Allgemein").padding(.top, 29)
            rows([.login, .update])
            if !s.canPaste { rule().padding(.top, 16); setting(.access) }
        }
    }
}
