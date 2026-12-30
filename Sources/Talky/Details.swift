import AppKit
import SwiftUI

extension Preferences {
    func menu(_ name: String, _ items: [String], _ value: Binding<Int>) -> some View {
        Menu {
            Picker(tr(name), selection: value) {
                ForEach(items.indices, id: \.self) { index in Text(items[index]).tag(index) }
            }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 8) {
                Text(items[value.wrappedValue]).type(15, .medium, -0.18).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.up.chevron.down").type(11.5, .semibold)
            }.foregroundStyle(c.accent).frame(height: 34).contentShape(Rectangle())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).frame(maxWidth: 248, alignment: .trailing).font(
            .system(size: 15, weight: .medium)
        )
        .accessibilityLabel(tr(name)).accessibilityValue(items[value.wrappedValue])
    }
    func choice(_ name: String, _ items: [String], _ value: Binding<Int>, _ help: String? = nil) -> some View {
        HStack(spacing: 16) {
            label(name, help)
            Spacer(minLength: 0)
            menu(name, items, value)
        }.frame(minHeight: 56)
    }
    var monitor: some View {
        HStack(spacing: 18) {
            Button {
                if !s.mic { s.requestMicrophone() } else if s.testing { s.cancel() } else { s.testMicrophone() }
            } label: {
                Image(systemName: s.testing ? "stop.fill" : s.mic ? "mic.fill" : "mic.slash.fill")
                    .font(.system(size: s.testing ? 17 : 22, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(
                        LinearGradient(
                            colors: s.testing
                                ? [Color(rgb: 0xFF6754), Color(rgb: 0xE72F45)] : [Color(rgb: 0x5C87FF), Color(rgb: 0x3455EB)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle()
                    )
                    .shadow(color: c.accent.opacity(0.14), radius: 8, y: 4)
            }.buttonStyle(.plain)
                .accessibilityLabel(s.testing ? "Test beenden" : s.mic ? "Mikrofon testen" : "Mikrofon erlauben").disabled(
                    s.recording || s.busy)
            VStack(alignment: .leading, spacing: 7) {
                Text(
                    s.recording || s.busy
                        ? "Diktat läuft" : s.testing ? "Test läuft" : s.mic ? "Mikrofon testen" : "Mikrofon erlauben"
                ).type(20, .semibold, -0.45)
                Text(
                    s.recording || s.busy
                        ? "Test nach dem Diktat verfügbar"
                        : s.mic ? "4 Sekunden · Ohne Transkription" : "Klicke zum Freigeben auf das Mikrofon."
                ).type(14).foregroundStyle(c.secondary)
            }.fixedSize()
            Spacer(minLength: 0)
            Group {
                if s.testing {
                    InputWave(meter: s.meter, dark: c.dark).frame(height: 70)
                } else {
                    VoiceMark(dark: c.dark, active: false, phase: 0.38)
                }
            }.frame(maxWidth: 230, maxHeight: 88).accessibilityHidden(true)
        }.frame(height: 113).padding(.bottom, 5)
    }
    var microphone: some View {
        VStack(alignment: .leading, spacing: 0) {
            rows([.monitor, .input, .gain])
            section("Beim Diktieren").padding(.top, 30)
            rows([.pill, .sound, .pause])
        }
    }
    var gain: String { String(format: s.gain > 0 ? "+%.0f dB" : "%.0f dB", s.gain) }
    var language: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !s.choices.contains(s.model) { setting(.model).padding(.bottom, 22) }
            rows([.language, .clean])
            HStack(spacing: 14) {
                Image(systemName: "waveform").type(21, .medium).foregroundStyle(c.accent)
                HStack(spacing: 0) {
                    Text("Wir sehen uns ")
                    if !Model.canClean(s.model) || !s.clean { Text("ähm ").foregroundStyle(c.accent) }
                    Text("am Donnerstag.")
                }.type(17, .medium, -0.3)
            }.padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading).frame(height: 69)
                .background(c.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 10)
            section("Lokale Erkennung").padding(.top, 37)
            if s.choices.contains(s.model) { setting(.model); rule() }
            setting(.unload)

        }
    }
    var example: String { s.style.apply(tr("danke für deine Nachricht.")) }
    var style: some View {
        VStack(alignment: .leading, spacing: 0) {
            setting(.style)
            HStack(spacing: 17) {
                Image(systemName: "quote.opening").font(.system(size: 23, weight: .semibold)).foregroundStyle(c.accent)
                Text(example).type(19, .medium, -0.38)
            }.padding(.horizontal, 21).frame(maxWidth: .infinity, alignment: .leading).frame(height: 77)
                .background(c.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.top, 6).padding(.bottom, 10).accessibilityElement(children: .combine).accessibilityLabel(
                    tr("Beispiel. %@", example))
            setting(.format)
            setting(.apps).padding(.top, 26)
        }
    }
    var learning: Binding<Int> {
        Binding(
            get: { s.learn ? s.auto ? 0 : 1 : 2 },
            set: { v in
                s.learn = v != 2; if s.learn { s.auto = v == 0 }
            }
        )
    }
    var privacy: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !s.canPaste { setting(.access).padding(.bottom, 10) }
            section("Verlauf").padding(.top, 16)
            rows([.remember, .visibility, .clear])
            section("Wörterbuch und Einfügen").padding(.top, 31)
            rows(s.canPaste ? [.learn, .access, .paste] : [.learn, .paste])
        }
    }
}
