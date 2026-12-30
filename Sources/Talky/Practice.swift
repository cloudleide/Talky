import AppKit
import SwiftUI

@MainActor final class Lesson: ObservableObject {
    enum Phase { case waiting, holding, complete }
    @Published var phase = Phase.waiting
    func press() { if phase == .waiting { phase = .holding } }
    func release() { if phase == .holding { phase = .complete } }
    func cancel() { phase = .waiting }
}
struct Practice: View {
    @ObservedObject var lesson: Lesson
    var close: () -> Void
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var minimal
    var c: Palette { Palette(dark: scheme == .dark) }
    var held: Bool { lesson.phase == .holding }
    var done: Bool { lesson.phase == .complete }
    var cap: some View {
        Keycap(dark: c.dark, held: held)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { _ in lesson.press() }.onEnded { _ in
                    lesson.release()
                }
            )
            .accessibilityElement(children: .ignore).accessibilityLabel("fn-Taste")
            .accessibilityAddTraits(.isButton).accessibilityAction {
                if held { lesson.release() } else { lesson.press() }
            }
            .accessibilityValue(held ? "Gedrückt" : "Losgelassen")
            .animation(minimal ? nil : .easeOut(duration: 0.08), value: held)
    }
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 25, paused: !held || minimal)) { context in
                    if held {
                        Resonance(
                            dark: c.dark, active: true,
                            phase: minimal ? 0.1 : context.date.timeIntervalSinceReferenceDate * 3)
                    } else {
                        VoiceMark(dark: c.dark, active: false, phase: 0.75)
                    }
                }.frame(width: 422, height: 114).accessibilityHidden(true)
                cap
            }.frame(height: 156)
            Text(
                done
                    ? "Dein Text ist da" : held ? "Lass die Taste wieder los" : "Halte die fn-Taste gedrückt"
            )
            .type(26, .semibold, -0.75)
            Text(
                done
                    ? "So diktierst du in jeder App mit einem Textfeld."
                    : held
                        ? "Beim Loslassen fügt Talky den Text ein."
                        : "Auf deiner Tastatur oder mit der Maus hier im Fenster."
            )
            .type(15).foregroundStyle(c.secondary).padding(.top, 10)
            HStack(spacing: 1) {
                if !done { Rectangle().fill(c.accent).frame(width: 1.4, height: 21) }
                Text(
                    done
                        ? "Wir treffen uns morgen um neun."
                        : held ? "Diktat läuft …" : "Hier erscheint dein Text …"
                )
                .type(16).foregroundStyle(done ? c.ink : c.secondary)
                Spacer()
                if done {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(
                        c.accent)
                }
            }.padding(.horizontal, 17).frame(height: 58)
                .background(c.surface, in: RoundedRectangle(cornerRadius: 13))
                .overlay(
                    RoundedRectangle(cornerRadius: 13).strokeBorder(
                        held ? c.accent : c.rule, lineWidth: held ? 1.5 : 0.6)
                )
                .padding(.top, 34)
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "mic.slash").foregroundStyle(c.secondary)
                Text("Übung ohne Mikrofon").type(13).foregroundStyle(c.secondary)
                Spacer()
                if done { Button("Noch einmal") { lesson.cancel() }.controlSize(.large) }
                Button(done ? "Fertig" : "Schließen", action: close).controlSize(.large).keyboardShortcut(
                    .defaultAction)
            }
        }.padding(.horizontal, 42).padding(.bottom, 30).padding(.top, 16)
            .onExitCommand { close() }.frame(width: 536, height: 402).background(c.base).foregroundStyle(c.ink).tint(c.accent)
    }
}
@MainActor final class PracticeWindow: NSObject, NSWindowDelegate {
    let win: NSWindow
    let lesson = Lesson()
    override init() {
        win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 536, height: 402),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        super.init()
        win.title = tr("Diktieren üben")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false
        win.backgroundColor = NSColor(name: nil) { app in
            NSColor(Palette(dark: app.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua).base)
        }
        win.contentView = NSHostingView(
            rootView: Practice(lesson: lesson) { [weak self] in self?.win.performClose(nil) })
        win.delegate = self
        win.center()
    }
    func windowDidResignKey(_ notification: Notification) {
        if lesson.phase == .holding { lesson.cancel() }
    }
}

struct Keycap: View {
    let dark: Bool
    let held: Bool
    var body: some View {
        let surface = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return ZStack {
            surface.fill(Color(rgb: dark ? 0x242930 : 0xC8D0DB))
                .offset(y: held ? 2 : 6)
                .shadow(
                    color: Color.black.opacity(held ? 0.08 : 0.16), radius: held ? 3 : 8, y: held ? 2 : 7)
            surface.fill(
                LinearGradient(
                    colors: dark
                        ? [Color(rgb: 0x434956), Color(rgb: 0x2F3541)] : [.white, Color(rgb: 0xF5F7FC)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            surface.strokeBorder(Palette(dark: dark).ink.opacity(0.13), lineWidth: 1)
            surface.inset(by: 1).strokeBorder(.white.opacity(dark ? 0.11 : 0.86), lineWidth: 1)
            VStack {
                Text("fn").type(21, .medium, -0.5).frame(maxWidth: .infinity, alignment: .trailing)
                Spacer()
                Image(systemName: "globe").font(.system(size: 22, weight: .regular)).frame(
                    maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 13).padding(.vertical, 11).foregroundStyle(
                held ? Palette(dark: dark).accent : Palette(dark: dark).ink)
        }.frame(width: 91, height: 89).offset(y: held ? 4 : 0)
    }
}

// Only the keyboard lesson simulates sound. It never opens the microphone.
private struct Resonance: View {
    var dark: Bool
    var active: Bool
    var phase: Double
    var body: some View {
        Canvas { g, size in
            let count = max(2, Int(size.width / (size.height > 24 ? 5 : 3.5)))
            let hi = Color(rgb: dark ? 0x7AC8FF : 0x2496F6)
            let lo = Color(rgb: dark ? 0xA099FF : 0x484AEA)
            let shade = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [hi, lo, hi]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
            for i in 0..<count {
                let x = Double(i) / Double(count - 1)
                let dx = size.width * x
                func bell(_ t: Double, _ radius: Double) -> Double {
                    exp(-pow((x - t) / radius, 2))
                }
                let amp =
                    0.36 * bell(0.16, 0.06) + 0.76 * bell(0.335, 0.052) + 0.33 * bell(0.476, 0.068) + 1.08
                    * bell(0.618, 0.048) + 0.37 * bell(0.74, 0.036) + 0.22 * bell(0.84, 0.055)
                let v = sin(Double(i) * 1.336 + phase)
                let a = amp * (0.62 + 0.38 * v * v)
                let h = 2 + min(1.0, a) * (active ? size.height * 0.9 : 0)
                let line = CGPath(
                    roundedRect: CGRect(
                        x: dx, y: (size.height - h) / 2, width: size.height > 24 ? 3.3 : 2.1, height: h),
                    cornerWidth: 1.6, cornerHeight: 1.6, transform: nil)
                var layer = g
                layer.opacity = active ? 0.26 + min(0.74, a * 1.95) : 0.33
                layer.fill(Path(line), with: shade)
            }
        }
    }
}
