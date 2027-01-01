import Foundation
import CoreMIDI

/// One physical control on the PBF4.
enum ControlKind: String, Codable, CaseIterable {
    case knob, fader, button
}

struct ControlID: Hashable, Codable {
    var kind: ControlKind
    var column: Int   // 0...3
}

/// What a control sends: a CC or a note on a MIDI channel (0...15).
struct MIDIBinding: Codable, Equatable {
    var channel: UInt8
    var number: UInt8
    var isNote: Bool
    /// Pitch bend: a 14-bit value (16,384 steps) instead of 128. Nil in bindings saved before.
    var isBend: Bool? = nil

    var label: String {
        if isBend == true { return "Pitch bend (14-bit) · ch \(channel + 1)" }
        return (isNote ? "Note " : "CC ") + "\(number) · ch \(channel + 1)"
    }
}

/// MIDI input from the Intech Grid PBF4 (any MIDI source, really), plus LED colour output.
final class MIDIController {
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()

    /// (binding, value 0...1) — always delivered on the main thread.
    var onMessage: ((MIDIBinding, Double) -> Void)?
    /// Called on the main thread when devices come or go. Bool = a Grid/Intech device is present.
    var onDevicesChanged: ((Bool, [String]) -> Void)?

    func start() {
        let status = MIDIClientCreateWithBlock("Lumen" as CFString, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.connectSources() }
        }
        guard status == noErr else { return }
        MIDIInputPortCreateWithBlock(client, "Lumen In" as CFString, &inPort) { [weak self] list, _ in
            self?.handle(list)
        }
        MIDIOutputPortCreate(client, "Lumen Out" as CFString, &outPort)
        connectSources()
    }

    private func name(of obj: MIDIObjectRef) -> String {
        var cf: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(obj, kMIDIPropertyDisplayName, &cf) == noErr, let s = cf?.takeRetainedValue() {
            return s as String
        }
        return "?"
    }

    private func isGrid(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.contains("grid") || n.contains("intech")
    }

    private func connectSources() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            MIDIPortConnectSource(inPort, src, nil)   // connecting twice is harmless
            names.append(name(of: src))
        }
        let gridPresent = names.contains(where: isGrid)
        onDevicesChanged?(gridPresent, names)
    }

    private func handle(_ list: UnsafePointer<MIDIPacketList>) {
        var messages: [(MIDIBinding, Double)] = []
        for packet in list.unsafeSequence() {
            let length = Int(packet.pointee.length)
            let bytes: [UInt8] = withUnsafeBytes(of: packet.pointee.data) { raw in
                Array(raw.prefix(length))
            }
            var i = 0
            while i < bytes.count {
                let status = bytes[i]
                guard status & 0x80 != 0 else { i += 1; continue }
                let type = status & 0xF0
                let channel = status & 0x0F
                if type == 0xE0 && i + 2 < bytes.count {
                    // Pitch bend: 14-bit, LSB first
                    let value = Double(Int(bytes[i + 1] & 0x7F) | (Int(bytes[i + 2] & 0x7F) << 7)) / 16383.0
                    messages.append((MIDIBinding(channel: channel, number: 0, isNote: false, isBend: true), value))
                    i += 3
                } else if (type == 0xB0 || type == 0x90 || type == 0x80) && i + 2 < bytes.count {
                    let number = bytes[i + 1]
                    var value = Double(bytes[i + 2]) / 127.0
                    if type == 0x80 { value = 0 }
                    messages.append((MIDIBinding(channel: channel, number: number, isNote: type != 0xB0), value))
                    i += 3
                } else {
                    i += 1
                }
            }
        }
        guard !messages.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            for (b, v) in messages { self?.onMessage?(b, v) }
        }
    }

    /// LED colours for the 4 columns. Sent as CCs on MIDI channel 16:
    /// column c (0...3) → CC (100 + c*3) = red, +1 = green, +2 = blue, values 0...127.
    /// The PBF4 needs a small script (Grid Editor) that turns these into LED colours.
    /// LED colours as CC 100–111 (R, G, B per column):
    /// fader LEDs on MIDI channel 16, knob LEDs on channel 15, button LEDs on channel 14.
    func sendLEDs(fader: [RGB], knob: [RGB], button: [RGB]) {
        var bytes: [UInt8] = []
        for (status, colours) in [(UInt8(0xBF), fader), (UInt8(0xBE), knob), (UInt8(0xBD), button)] {
            for (c, col) in colours.enumerated() {
                let base = UInt8(100 + c * 3)
                for (k, v) in [col.r, col.g, col.b].enumerated() {
                    bytes.append(contentsOf: [status, base + UInt8(k), UInt8(min(127, max(0, Int(v * 127))))])
                }
            }
        }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: 1024, alignment: 8)
        defer { raw.deallocate() }
        let list = raw.bindMemory(to: MIDIPacketList.self, capacity: 1)
        let first = MIDIPacketListInit(list)
        _ = MIDIPacketListAdd(list, 1024, first, 0, bytes.count, bytes)
        for i in 0..<MIDIGetNumberOfDestinations() {
            let dest = MIDIGetDestination(i)
            if isGrid(name(of: dest)) { MIDISend(outPort, dest, list) }
        }
    }
}
