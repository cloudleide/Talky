import AppKit
import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(
            .sRGB, red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
            blue: Double(rgb & 255) / 255, opacity: 1)
    }
}
struct Palette {
    let dark: Bool
    var base: Color { Color(rgb: dark ? 0x191B20 : 0xFFFFFF) }
    var ink: Color { Color(rgb: dark ? 0xF5F7FE : 0x171C29) }
    var secondary: Color { Color(rgb: dark ? 0xB0B5C3 : 0x697181) }
    var faint: Color { Color(rgb: dark ? 0x989FAF : 0x687283) }
    var accent: Color { Color(rgb: dark ? 0x92ACFF : 0x3254DC) }
    var rule: Color { ink.opacity(dark ? 0.125 : 0.095) }
    var surface: Color { Color(rgb: dark ? 0x222631 : 0xF4F7FF) }
}
extension View {
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular, _ spacing: CGFloat = 0) -> some View {
        font(.system(size: size, weight: weight)).tracking(spacing)
    }
}
struct VoiceMark: View {
    var dark: Bool
    var active: Bool
    var phase: Double
    private func wave(_ x: Double, curve t: Double) -> Double {
        let angle = x * Double.pi
        let envelope = pow(max(0, sin(angle)), 1.75)
        let primary = sin(angle * 5.4 - 0.4 + t * 3.1 + phase)
        let offset = 0.8 - phase * 0.8
        let secondary = sin(angle * 3.1 + t * 1.1 + offset)
        return envelope * (primary * 0.71 + secondary * 0.29)
    }
    var body: some View {
        Canvas { g, bounds in
            let w = bounds.width
            let h = bounds.height
            let first = Color(rgb: dark ? 0x53D4FD : 0x0F9EFF)
            let mid = Color(rgb: dark ? 0x96AEFF : 0x3852E9)
            let end = Color(rgb: dark ? 0x8497FF : 0x4749F0)
            let shade = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [first.opacity(0), first, mid, end, first, first.opacity(0)]),
                startPoint: .zero, endPoint: CGPoint(x: w, y: 0))
            for j in 0..<38 {
                let t = Double(j) / 37
                var line = Path()
                for i in 0...148 {
                    let x = Double(i) / 148
                    let z = wave(x, curve: t)
                    let amp = active ? 0.48 : 0.39
                    let point = CGPoint(x: x * w, y: h * (0.50 + amp * z))
                    if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                var layer = g
                layer.opacity = 0.23 + 0.52 * pow(abs(t - 0.5) * 2, 3)
                layer.stroke(line, with: shade, lineWidth: 0.88)
            }
        }.accessibilityHidden(true)
    }
}
struct VoiceButton: ButtonStyle {
    let color: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 64, height: 64)
            .background(
                LinearGradient(
                    colors: color
                        ? [Color(rgb: 0xFF6754), Color(rgb: 0xE72F45)]
                        : [Color(rgb: 0x5C87FF), Color(rgb: 0x3455EB)], startPoint: .topLeading,
                    endPoint: .bottomTrailing), in: Circle()
            )
            .overlay(Circle().strokeBorder(.white.opacity(0.19), lineWidth: 1))
            .compositingGroup()
            .shadow(color: (color ? Color.red : Color.blue).opacity(0.17), radius: 9, y: 5)
            .scaleEffect(configuration.isPressed ? 0.947 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
struct VoiceHeader: View {
    @ObservedObject var store: Talky
    @State private var hoveringHint = false
    let colors: Palette
    var active: Bool { store.recording }
    var processing: Bool { store.busy }
    var body: some View {
        HStack(spacing: 20) {
            Button {
                store.toggle()
            } label: {
                Image(systemName: processing ? "ellipsis" : active ? "stop.fill" : "mic.fill")
                    .font(.system(size: active ? 21 : 27, weight: .medium)).foregroundStyle(.white)
            }.buttonStyle(VoiceButton(color: active)).disabled(processing)
                .help(active ? "Aufnahme beenden" : "Diktat starten  ⌘N").accessibilityLabel(
                    active ? "Aufnahme beenden" : "Diktat starten")
            VStack(alignment: .leading, spacing: 9) {
                Text(processing ? "Transkribiere …" : active ? "Aufnahme läuft" : "Diktat starten")
                    .type(26, .semibold, -0.75)
                if active {
                    HStack(spacing: 7) {
                        Text(store.began, style: .timer)
                            .monospacedDigit().fixedSize()
                        Text("·  Esc zum Verwerfen")
                    }.type(14).foregroundStyle(colors.secondary)
                } else if processing {
                    Text("Auf diesem Mac").type(14).foregroundStyle(colors.secondary)
                } else {
                    Button {
                        store.openPractice()
                    } label: {
                        HStack(spacing: 6) {
                            Text("fn").type(12.5, .medium).padding(.horizontal, 6).frame(height: 21)
                                .background(colors.ink.opacity(0.045), in: RoundedRectangle(cornerRadius: 5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5).strokeBorder(colors.rule, lineWidth: 0.8))
                            Text("halten und sprechen").type(14)
                        }.foregroundStyle(hoveringHint ? colors.accent : colors.secondary).contentShape(
                            Rectangle())
                    }
                    .buttonStyle(.plain).onHover { hoveringHint = $0 }.help("Diktieren ohne Mikrofon üben")
                    .accessibilityLabel("fn halten und sprechen. Diktieren üben")
                }
            }.fixedSize()
            Spacer(minLength: 0)
            Group {
                if active {
                    InputWave(meter: store.meter, dark: colors.dark).frame(height: 87)
                } else {
                    VoiceMark(dark: colors.dark, active: false, phase: 0.38)
                }
            }.frame(maxWidth: 300, maxHeight: 112)
        }.frame(height: 142)
    }
}

/// A wider rendering of the same input level history used by the floating indicator.
struct InputWave: View {
    @ObservedObject var meter: Meter
    let dark: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        GeometryReader { geometry in
            let count = geometry.size.width < 120 ? min(meter.levels.count, 16) : meter.levels.count
            let step = geometry.size.width / CGFloat(count)
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .frame(
                            width: min(5, step * 0.56),
                            height: max(2, geometry.size.height * meter.levels[meter.levels.count - count + i] / 23)
                        )
                        .frame(width: step, height: geometry.size.height)
                }
            }.foregroundStyle(
                LinearGradient(
                    colors: dark
                        ? [Color(rgb: 0x7AC8FF), Color(rgb: 0xA099FF), Color(rgb: 0x7AC8FF)]
                        : [Color(rgb: 0x2496F6), Color(rgb: 0x484AEA), Color(rgb: 0x2496F6)], startPoint: .leading,
                    endPoint: .trailing)
            )
            .animation(reduceMotion ? nil : .easeOut(duration: 0.065), value: meter.levels)
        }.accessibilityHidden(true)
    }
}
