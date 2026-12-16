import Foundation
import Darwin

/// Sends DMX frames to an ENTTEC DMX USB Pro (label 6, "Output Only Send DMX Packet").
/// macOS sees the Pro as /dev/cu.usbserial-XXXX with Apple's own FTDI driver.
final class DMXOutput {
    private let queue = DispatchQueue(label: "be.ianbauters.lumen.dmx")
    private var fd: Int32 = -1
    private var busy = false
    private(set) var portPath: String?

    /// Called on the main thread when the connection changes.
    var onStatus: ((Bool, String?) -> Void)?

    private var lastAttempt = Date.distantPast

    var isOpen: Bool { fd >= 0 }

    /// Try to find and open the interface (at most every 2 seconds).
    func connectIfNeeded() {
        guard fd < 0, Date().timeIntervalSince(lastAttempt) > 2 else { return }
        lastAttempt = Date()
        queue.async { [weak self] in self?.openFirstPort() }
    }

    static func candidatePorts() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
        return names.filter { $0.hasPrefix("cu.usbserial") }.sorted().map { "/dev/" + $0 }
    }

    private func openFirstPort() {
        guard fd < 0 else { return }
        for path in DMXOutput.candidatePorts() {
            let handle = open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
            if handle < 0 { continue }
            var t = termios()
            if tcgetattr(handle, &t) == 0 {
                cfmakeraw(&t)
                cfsetspeed(&t, speed_t(B57600))
                t.c_cflag |= tcflag_t(CLOCAL | CREAD)
                _ = tcsetattr(handle, TCSANOW, &t)
            }
            // Back to blocking writes; we write from our own queue.
            _ = fcntl(handle, F_SETFL, 0)
            fd = handle
            portPath = path
            DispatchQueue.main.async { self.onStatus?(true, path) }
            return
        }
    }

    private static func packet(_ channels: [UInt8]) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: 513)          // data[0] = start code 0
        for i in 0..<min(512, channels.count) { data[i + 1] = channels[i] }
        let length = data.count
        var packet: [UInt8] = [0x7E, 6, UInt8(length & 0xFF), UInt8((length >> 8) & 0xFF)]
        packet.append(contentsOf: data)
        packet.append(0xE7)
        return packet
    }

    private func writePacket(_ packet: [UInt8]) {
        guard fd >= 0 else { return }
        let written = packet.withUnsafeBytes { buf -> Int in
            write(fd, buf.baseAddress, buf.count)
        }
        if written < 0 { closePort() }
    }

    /// Send one universe (512 channels). Skips the frame if the previous one is still being written.
    func send(_ channels: [UInt8]) {
        guard fd >= 0 else { connectIfNeeded(); return }
        if busy { return }
        busy = true
        let p = DMXOutput.packet(channels)
        queue.async { [weak self] in
            self?.writePacket(p)
            self?.busy = false
        }
    }

    /// Send and wait (used when quitting, to leave the lights dark).
    func sendAndWait(_ channels: [UInt8]) {
        let p = DMXOutput.packet(channels)
        queue.sync { writePacket(p) }
    }

    private func closePort() {
        if fd >= 0 { close(fd) }
        fd = -1
        portPath = nil
        DispatchQueue.main.async { self.onStatus?(false, nil) }
    }

    func shutdown() {
        queue.sync {
            if fd >= 0 { close(fd) }
            fd = -1
        }
    }
}
