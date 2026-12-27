import Cocoa
import CoreAudio

/// Pauses music or video while dictating. macOS has no public way to pause
/// another app, so this sends the system's own pause and play commands. Unlike
/// the play/pause key they cannot start something that was not playing.
/// macOS does not tell other apps what is playing, so a known player that is
/// audibly playing stands in for that.
enum Media {
    static let players = [
        "com.apple.Music", "com.apple.TV", "com.apple.podcasts", "com.apple.QuickTimePlayerX", "com.apple.Safari", "com.apple.WebKit",
        "com.spotify.client", "com.tidal.desktop", "org.videolan.vlc", "com.colliderli.iina",
        "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser",
    ]

    /// The players that were audible when playback was paused.
    private static var paused: Set<AudioObjectID> = []
    /// Ends an earlier wait in `resume` when it changes.
    private static var round = 0

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, into value: inout T) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) } == noErr
    }

    /// The audio processes that are sending audio to an output, with their bundle identifiers.
    private static func outputs() -> [(process: AudioObjectID, bundle: String)] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return [] }
        return processes.compactMap { process in
            var bundle: Unmanaged<CFString>?
            guard running(process) == true, read(process, kAudioProcessPropertyBundleID, into: &bundle),
                  let name = bundle?.takeRetainedValue() as String? else { return nil }
            return (process, name)
        }
    }

    /// Whether the process is sending audio to an output, or `nil` once it has quit.
    private static func running(_ process: AudioObjectID) -> Bool? {
        var running = UInt32(0)
        return read(process, kAudioProcessPropertyIsRunningOutput, into: &running) ? running != 0 : nil
    }

    /// Bundle identifiers of all processes that are sending audio to an output.
    static func audible() -> [String] {
        outputs().map(\.bundle)
    }

    /// Pauses playback and reports whether a player was audible.
    static func pause() -> Bool {
        round += 1
        let playing = outputs().filter { output in players.contains { output.bundle.hasPrefix($0) } }.map(\.process)
        guard !playing.isEmpty else { return !paused.isEmpty }
        paused.formUnion(playing)
        send(1)
        return true
    }

    /// Resumes what `pause` stopped. A player that went quiet shows the pause
    /// reached it. If all of them still play, the sound was something else, such
    /// as a call, and a play command would start whatever was paused before.
    /// Players may keep their output open for a moment, so this waits for it.
    static func resume() {
        guard !paused.isEmpty else { return }
        round += 1
        wait(round, until: Date().addingTimeInterval(4))
    }

    private static func wait(_ id: Int, until end: Date) {
        guard id == round else { return }
        if paused.contains(where: { running($0) == false }) {
            paused = []
            send(0)
        } else if Date() < end, paused.contains(where: { running($0) != nil }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { wait(id, until: end) }
        } else {
            paused = []
        }
    }

    /// Sends play (0) or pause (1) to the app that macOS shows under Now Playing.
    private static func send(_ command: UInt32) {
        typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
        guard let remote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY),
              let symbol = dlsym(remote, "MRMediaRemoteSendCommand") else { return }
        _ = unsafeBitCast(symbol, to: Send.self)(command, nil)
    }
}
