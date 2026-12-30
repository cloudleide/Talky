import AppKit
import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(
            .sRGB, red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
            blue: Double(rgb & 255) / 255, opacity: 1)
    }
}

struct AppMark: View {
    private var tile: some View {
        let r = RoundedRectangle(cornerRadius: 187, style: .continuous)
        return ZStack {
            r.fill(
                LinearGradient(
                    colors: [Color(rgb: 0x5BCAFF), Color(rgb: 0x396FFF), Color(rgb: 0x343AD7)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            r.fill(
                RadialGradient(
                    colors: [.white.opacity(0.26), .clear], center: UnitPoint(x: 0.22, y: 0.08),
                    startRadius: 0, endRadius: 590))
            r.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.47), .white.opacity(0.06), Color.white.opacity(0.22)],
                    startPoint: .top, endPoint: .bottom), lineWidth: 6)
        }.frame(width: 824, height: 824).shadow(color: .black.opacity(0.24), radius: 21, y: 16)
    }
    private func stroke(_ n: Int) -> Path {
        Path { p in
            func move(_ x: Double, _ y: Double) { p.move(to: CGPoint(x: x, y: y)) }
            func curve(_ x: Double, _ y: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) {
                p.addCurve(
                    to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
            }
            if n == 0 {
                move(276, 199)
                curve(427, 675, 400, 123, 406, 473)
                curve(323, 646, 397, 691, 349, 691)
                curve(276, 199, 296, 582, 225, 279)
            }
            if n == 2 {
                move(77, 466)
                curve(276, 199, 179, 487, 185, 221)
                curve(380, 228, 306, 173, 354, 183)
                curve(202, 579, 306, 180, 329, 602)
                curve(77, 466, 151, 572, 98, 497)
            }
        }
    }
    var body: some View {
        ZStack {
            tile
            ZStack {
                stroke(0).fill(
                    LinearGradient(
                        colors: [Color(rgb: 0xDDEEFF), Color(rgb: 0x88BCFF), Color(rgb: 0xCACDFF)],
                        startPoint: .leading, endPoint: .trailing))
                stroke(2).fill(
                    LinearGradient(
                        colors: [.white, Color(rgb: 0xE2F8FF)], startPoint: .top, endPoint: .bottom))
                stroke(2).fill(
                    LinearGradient(
                        colors: [Color(rgb: 0xc2eaff), .white], startPoint: .top, endPoint: .bottom)
                ).rotationEffect(.degrees(180))
            }.frame(width: 703, height: 874).scaleEffect(x: 1.04, y: 0.96).compositingGroup().shadow(
                color: Color(rgb: 0x1014a3).opacity(0.22), radius: 19, y: 15)
        }.frame(width: 1024, height: 1024)
    }
}

let folder = URL(fileURLWithPath: ".build.noindex/Talky.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
try MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: AppMark())
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            renderer.scale = CGFloat(size * scale) / 1024
            guard let icon = renderer.cgImage,
                let data = NSBitmapImageRep(cgImage: icon).representation(using: .png, properties: [:])
            else {
                throw CocoaError(.fileWriteUnknown)
            }
            try data.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x":"").png"))
        }
    }
}
