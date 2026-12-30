import SwiftUI
import AVFoundation

// MARK: Windows

extension Talky {
    /// Shows the overlay at the bottom of the screen under the pointer.
    func show(_ title: String) {
        dismissal?.cancel()
        (message, undoable) = (title, false)
        guard overlay else { hide(); return }
        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(origin: .zero, size: HUD.size), styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            let view = NSHostingView(rootView: HUD(app: self))
            view.sizingOptions = []
            view.frame = NSRect(origin: .zero, size: HUD.size)
            panel.contentView = view
            self.panel = panel
        }
        panel?.ignoresMouseEvents = true
        guard let panel, !panel.isVisible else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - HUD.size.width / 2, y: frame.minY + 12))
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        dismissal?.cancel()
        panel?.orderOut(nil)
    }

    /// Shows a short notice. With `undo` it stays longer and can be clicked to take the learned word back.
    func flash(_ text: String, undo: Bool = false) {
        guard !recording, !busy else { return }
        show(text)
        undoable = undo
        panel?.ignoresMouseEvents = !undo
        let work = DispatchWorkItem { self.hide() }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (text == HUD.copied ? 0.8 : undo ? 6 : 2), execute: work)
    }

    func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async { self.refresh() } }
        } else {
            openPrivacy("Microphone")
        }
    }
}

// MARK: Overlay

final class Meter: ObservableObject {
    static let idle = Array(repeating: CGFloat(3), count: 54)
    @Published var levels = idle
    /// Adds a loudness in decibels as the newest bar.
    func push(_ decibels: Float) {
        levels = Array(levels.dropFirst()) + [max(3, min(23, CGFloat(decibels + 55) * 0.55))]
    }
}

struct HUD: View {
    static let size = CGSize(width: 356, height: 54)
    static let copied = "Kopiert"
    @ObservedObject var app: Talky
    var body: some View {
        let compact = app.recording || app.message == Self.copied
        HStack(spacing: 5) {
            if app.recording {
                if app.locked {
                    Image(systemName: "lock.fill").font(.system(size: 8, weight: .bold)).opacity(0.6)
                }
                Image(systemName: "mic.fill").font(.system(size: 12))
                InputWave(meter: app.meter, dark: true).frame(width: 73, height: 18)
            } else if compact {
                Label("⌘V", systemImage: "checkmark").font(.system(size: 11, weight: .semibold))
            } else {
                Text(app.message).font(.system(size: 11, weight: .medium)).lineLimit(1).padding(.leading, 12).padding(
                    .trailing, app.undoable ? 3 : 12)
                if app.undoable {
                    Button("Rückgängig") { app.undoLearning() }.buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
                        .underline().padding(.trailing, 12)
                }
            }
        }
        .foregroundStyle(.white)
        .frame(width: app.recording ? 137 : compact ? 76 : nil, height: 34)
        .background(Color(rgb: 0x151925), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
        .frame(width: Self.size.width, height: Self.size.height)
        .animation(.snappy(duration: 0.2), value: app.locked)
    }
}
