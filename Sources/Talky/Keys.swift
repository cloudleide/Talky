import Cocoa
import Carbon.HIToolbox

enum Keys {
    /// A press shorter than this counts as a tap.
    static let tap = 0.3
    /// How long a tap waits for the second one that locks the recording.
    static let window = 0.4

    // Arrow keys can carry the same .function flag as Fn. Check the
    // specific hardware key instead of treating that flag as a key press.
    static func fnDown(read: (CGKeyCode) -> Bool = down) -> Bool {
        read(CGKeyCode(kVK_Function))
    }

    static func down(_ key: CGKeyCode) -> Bool { CGEventSource.keyState(.hidSystemState, key: key) }

    /// Sends ⌘ with a key to one app.
    static func command(_ key: Int, to pid: pid_t) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.postToPid(pid)
        }
    }

    /// Reports every Fn press and release, and Escape presses. Polling needs no extra permission.
    static func watch(fn: @escaping (Bool) -> Void, escape: @escaping () -> Void) -> Timer {
        var (wasFn, wasEscape) = (fnDown(), false)
        let timer = Timer(timeInterval: 0.025, repeats: true) { _ in
            let (isFn, isEscape) = (fnDown(), down(CGKeyCode(kVK_Escape)))
            if isEscape, !wasEscape { escape() }
            if isFn != wasFn { fn(isFn) }
            (wasFn, wasEscape) = (isFn, isEscape)
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

/// Keeps Escape from the app in front while a recording runs. Otherwise discarding
/// a dictation would also cancel whatever that app is doing, such as a running agent.
final class EscapeGuard {
    private var port: CFMachPort?
    /// A recording is running.
    private var wanted = false
    /// An Escape press was withheld. Its repeats and its release are withheld too.
    private var down = false
    var pressed: () -> Void = {}
    /// True while Escape presses arrive here, so that polling must not report them again.
    var active: Bool { wanted && port.map { CGEvent.tapIsEnabled(tap: $0) } == true }

    /// Withholding keys needs the permission that pasting has. Without it Escape still reaches the app.
    func set(_ on: Bool) {
        wanted = on
        if on, port == nil, AXIsProcessTrusted() { install() }
        if let port, on || !down { CGEvent.tapEnable(tap: port, enable: on) }
    }

    private func install() {
        let keys = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, owner in
            guard let owner else { return Unmanaged.passUnretained(event) }
            return Unmanaged<EscapeGuard>.fromOpaque(owner).takeUnretainedValue().withholds(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: keys, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        if let port { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes) }
    }

    /// True when a key event must not reach the app in front.
    func withholds(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // macOS switches a slow tap off. The release may have been missed by then.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            down = false
            if wanted, let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard event.getIntegerValueField(.keyboardEventKeycode) == kVK_Escape else { return false }
        if type == .keyDown {
            guard wanted || down else { return false }
            if !down {
                down = true
                pressed()
            }
            return true
        }
        guard down else { return false }
        down = false
        if !wanted, let port { CGEvent.tapEnable(tap: port, enable: false) }
        return true
    }
}

extension Talky {
    /// Hold Fn to dictate and release to finish. Tap Fn twice to keep
    /// recording hands-free until the next press. A single tap is discarded.
    func press(_ down: Bool) {
        if down {
            if let tap {
                tap.cancel()
                self.tap = nil
                locked = true
                cue("Tink")
            } else if recording {
                stop()
            } else if !busy {
                held = true
                pressed = Date()
                start()
            }
        } else if held {
            held = false
            guard recording else { return }
            guard Date().timeIntervalSince(pressed) < Keys.tap else { stop(); return }
            let work = DispatchWorkItem { [weak self] in self?.cancel() }
            tap = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Keys.window, execute: work)
        }
    }

    @objc func enablePaste() {
        // Only a deliberate click in Talky may start the macOS approval flow.
        guard !CGPreflightPostEventAccess() else { refresh(); return }
        let requestedBefore = prefs.bool(forKey: "requestedPosting")
        prefs.set(true, forKey: "requestedPosting")
        let granted = CGRequestPostEventAccess()
        refresh()
        if !granted && requestedBefore { openPrivacy("Accessibility") }
    }

    func openPrivacy(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")!)
    }

    func deliver(_ text: String, to target: NSRunningApplication?) {
        refresh()
        let pastes = canPaste && target != nil && target != NSRunningApplication.current
        let saved = restore && pastes ? NSPasteboard.general.snapshot() : nil
        guard copy(text, transient: saved != nil), pastes, let target else { return }
        let change = NSPasteboard.general.changeCount
        paste(into: target, change: change, attempts: 20) {
            self.observe(text, in: target)
            guard let saved else { return }
            // Give the app time to read the pasteboard, then hand back what was there.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if NSPasteboard.general.changeCount == change { NSPasteboard.general.restore(saved) }
            }
        }
    }

    // Wait for the target to be in front and for held modifiers to clear.
    // Never paste into another app or after another copy.
    private func paste(into target: NSRunningApplication, change: Int, attempts: Int, done: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
            guard change == NSPasteboard.general.changeCount, !self.recording, !self.busy, !target.isTerminated,
                  !IsSecureEventInputEnabled(), CGPreflightPostEventAccess()
            else { return }
            let front = target.isActive && target.processIdentifier == NSWorkspace.shared.frontmostApplication?.processIdentifier
            if !front || Keys.fnDown() || !NSEvent.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                if attempts > 0 { self.paste(into: target, change: change, attempts: attempts - 1, done: done) }
                return
            }
            Keys.command(kVK_ANSI_V, to: target.processIdentifier)
            done()
        }
    }
}

extension NSPasteboard {
    func snapshot() -> [NSPasteboardItem] {
        (pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    func restore(_ items: [NSPasteboardItem]) {
        clearContents()
        writeObjects(items)
    }
}
