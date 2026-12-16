import Foundation
import AVFoundation
import CoreAudio

/// One cue that is sounding (or a Silence cue that is fading the rest out).
struct ActiveCue: Identifiable, Equatable {
    let id = UUID()
    let cueID: UUID
    let number: Int
    let name: String
    let isSilence: Bool
    let loop: Bool
    let stopOnNextGO: Bool
    let duration: Double
    let startedAt: Date
    var fadingOut = false
}

/// Plays audio cues with one AVAudioPlayer each. All calls on the main thread.
final class AudioPlayback: NSObject, AVAudioPlayerDelegate {
    private(set) var active: [ActiveCue] = []
    private var players: [UUID: AVAudioPlayer] = [:]
    private var panicUntil = Date.distantPast

    /// Called whenever `active` changes.
    var onChange: (() -> Void)?

    // MARK: GO

    func go(_ cue: Cue, number: Int, fileURL: URL?, stopFade: Double, device: String?) {
        if cue.kind == .silence {
            // Fade out everything that is playing over the silence length, then end by itself.
            let length = max(0.1, cue.duration)
            for a in active where !a.isSilence { fadeOut(a.id, over: length) }
            let entry = ActiveCue(cueID: cue.id, number: number, name: cue.name, isSilence: true, loop: false,
                                  stopOnNextGO: false, duration: length, startedAt: Date())
            active.append(entry)
            changed()
            DispatchQueue.main.asyncAfter(deadline: .now() + length) { [weak self] in
                self?.remove(entry.id)
            }
            return
        }

        // Cues marked "stop on next GO" fade out now.
        for a in active where a.stopOnNextGO && !a.fadingOut { fadeOut(a.id, over: stopFade) }

        guard let url = fileURL, let player = try? AVAudioPlayer(contentsOf: url) else { return }
        if let device, !device.isEmpty { player.currentDevice = device }
        player.numberOfLoops = cue.loop ? -1 : 0
        player.delegate = self
        player.volume = 1
        player.prepareToPlay()
        let entry = ActiveCue(cueID: cue.id, number: number, name: cue.name, isSilence: false, loop: cue.loop,
                              stopOnNextGO: cue.stopOnNextGO, duration: player.duration, startedAt: Date())
        players[entry.id] = player
        active.append(entry)
        player.play()
        changed()
    }

    // MARK: STOP (like QLab's panic: fade; again during the fade = stop at once)

    func stopAll(fade: Double) {
        if Date() < panicUntil || fade <= 0.05 {
            hardStop()
            return
        }
        panicUntil = Date().addingTimeInterval(fade)
        for a in active { fadeOut(a.id, over: fade) }
    }

    func stop(_ id: UUID, fade: Double) {
        fadeOut(id, over: fade)
    }

    func hardStop() {
        for (_, p) in players { p.stop() }
        players.removeAll()
        active.removeAll()
        panicUntil = .distantPast
        changed()
    }

    private func fadeOut(_ id: UUID, over seconds: Double) {
        guard let i = active.firstIndex(where: { $0.id == id }) else { return }
        active[i].fadingOut = true
        if let p = players[id] {
            if seconds <= 0.05 {
                p.stop()
                remove(id)
                return
            }
            p.setVolume(0, fadeDuration: seconds)
        }
        changed()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.players[id]?.stop()
            self?.remove(id)
        }
    }

    private func remove(_ id: UUID) {
        players[id] = nil
        let before = active.count
        active.removeAll { $0.id == id }
        if active.count != before { changed() }
    }

    private func changed() { onChange?() }

    // MARK: Time

    /// Seconds left in the current pass (for loops: until the loop point).
    func timeLeft(_ id: UUID) -> Double {
        guard let a = active.first(where: { $0.id == id }) else { return 0 }
        if a.isSilence { return max(0, a.duration - Date().timeIntervalSince(a.startedAt)) }
        guard let p = players[id] else { return 0 }
        return max(0, p.duration - p.currentTime)
    }

    func progress(_ id: UUID) -> Double {
        guard let a = active.first(where: { $0.id == id }) else { return 0 }
        if a.isSilence { return min(1, Date().timeIntervalSince(a.startedAt) / max(0.1, a.duration)) }
        guard let p = players[id], p.duration > 0 else { return 0 }
        return p.currentTime / p.duration
    }

    // MARK: AVAudioPlayerDelegate

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let id = self.players.first(where: { $0.value === player })?.key else { return }
            self.remove(id)
        }
    }

    /// Length of an audio file in seconds.
    static func duration(of url: URL) -> Double {
        (try? AVAudioPlayer(contentsOf: url))?.duration ?? 0
    }
}

/// The Mac's audio outputs (for the output picker).
enum AudioOutputs {
    struct Device: Hashable, Identifiable {
        let id: String      // CoreAudio UID
        let name: String
    }

    static func list() -> [Device] {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id -> Device? in
            guard outputChannels(id) > 0,
                  let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName) else { return nil }
            return Device(id: uid, name: name)
        }
    }

    private static func outputChannels(_ id: AudioDeviceID) -> Int {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                              mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: selector,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: CFString? = nil
        let status = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(id, &addr, 0, nil, &size, ptr)
        }
        guard status == noErr, let v = value else { return nil }
        return v as String
    }
}
