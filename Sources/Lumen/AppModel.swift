import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Live (not saved) state of one PBF4 column.
struct LiveColumn {
    var target: Double = 0          // where the fader is (0...1)
    var level: Double = 0           // where the light is now (fading towards target)
    var flash = false               // button held
    var lastTouched = Date.distantPast
    var colour: RGB = .white        // colour now (fading)
    var colourFrom: RGB = .white
    var colourTo: RGB = .white
    var colourStart = Date.distantPast
    var colourDuration: Double = 0
    // Pickup: a physical control only takes over once it passes the current value.
    var faderArmed = true
    var knobArmed = true
    var lastFaderMIDI: Double?
    var lastKnobMIDI: Double?
}

struct ColourWarning: Identifiable {
    let id = UUID()
    let column: Int
    let text: String
    let suggestion: RGB
}

final class AppModel: ObservableObject {
    static let shared = AppModel()

    // Settings
    @Published var language: Language = currentLanguage {
        didSet { currentLanguage = language; UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    @Published var openLastAtStartup: Bool = UserDefaults.standard.object(forKey: "openLast") as? Bool ?? true {
        didSet { UserDefaults.standard.set(openLastAtStartup, forKey: "openLast") }
    }

    // Venues (on this Mac)
    @Published var venues: [Venue] = [] { didSet { saveVenues() } }
    @Published var selectedVenueID: UUID? {
        didSet { UserDefaults.standard.set(selectedVenueID?.uuidString, forKey: "venue") }
    }

    // Show
    @Published var show: Show? { didSet { scheduleAutosave() } }
    @Published var showURL: URL?
    @Published var recents: [URL] = []
    @Published var venueMismatch: String?

    // UI state
    @Published var editMode = false
    @Published var selectedColumn = 0
    @Published var blackout = false
    @Published var colourWarning: ColourWarning?

    // Hardware
    @Published var dmxConnected = false
    @Published var dmxPort: String?
    @Published var gridConnected = false
    @Published var midiSources: [String] = []
    @Published var bindings: [ControlID: MIDIBinding] = [:]
    @Published var learning: ControlID?
    @Published var lastMIDI: String = ""

    // Live
    @Published var live: [LiveColumn] = Array(repeating: LiveColumn(), count: 4)

    private let dmx = DMXOutput()
    private let midi = MIDIController()
    private var timer: Timer?
    private var lastTick = Date()
    private var lastColourPerFixture: [Int: RGB] = [:]
    private var lastLEDs: [RGB] = []
    private var lastLEDSend = Date.distantPast
    private var autosaveWork: DispatchWorkItem?

    var venue: Venue? {
        venues.first { $0.id == selectedVenueID } ?? venues.first
    }

    // MARK: - Start

    init() {
        loadVenues()
        if let s = UserDefaults.standard.string(forKey: "venue"), let id = UUID(uuidString: s),
           venues.contains(where: { $0.id == id }) {
            selectedVenueID = id
        } else {
            selectedVenueID = venues.first?.id
        }
        recents = (UserDefaults.standard.stringArray(forKey: "recents") ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        loadBindings()
    }

    func start() {
        dmx.onStatus = { [weak self] connected, path in
            self?.dmxConnected = connected
            self?.dmxPort = path
        }
        midi.onDevicesChanged = { [weak self] grid, names in
            guard let self else { return }
            if grid && !self.gridConnected { self.armPickup() }
            self.gridConnected = grid
            self.midiSources = names
            self.lastLEDs = []
        }
        midi.onMessage = { [weak self] b, v in self?.handleMIDI(b, v) }
        midi.start()
        dmx.connectIfNeeded()

        let t = Timer(timeInterval: 1.0 / 40.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        if openLastAtStartup, let url = recents.first {
            openShow(url)
        }
    }

    func stop() {
        flushAutosave()
        timer?.invalidate()
        dmx.sendAndWait([UInt8](repeating: 0, count: 512))
        dmx.shutdown()
    }

    // MARK: - Venues

    private var venuesURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lumen", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("venues.json")
    }

    private var loadingVenues = false

    private func loadVenues() {
        loadingVenues = true
        if let data = try? Data(contentsOf: venuesURL),
           let list = try? JSONDecoder().decode([Venue].self, from: data) {
            venues = list
        }
        if venues.isEmpty {
            venues = [Venue(name: T("My venue", "Mijn zaal"))]
        }
        loadingVenues = false
        saveVenues()
    }

    private func saveVenues() {
        guard !loadingVenues else { return }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(venues) { try? data.write(to: venuesURL, options: .atomic) }
    }

    func addVenue(named name: String) {
        let v = Venue(name: name)
        venues.append(v)
        selectedVenueID = v.id
    }

    func updateVenue(_ v: Venue) {
        if let i = venues.firstIndex(where: { $0.id == v.id }) { venues[i] = v }
    }

    func deleteVenue(_ id: UUID) {
        venues.removeAll { $0.id == id }
        if venues.isEmpty { venues = [Venue(name: T("My venue", "Mijn zaal"))] }
        if !venues.contains(where: { $0.id == selectedVenueID }) { selectedVenueID = venues.first?.id }
    }

    func selectVenue(_ id: UUID) {
        selectedVenueID = id
        if var s = show, let v = venue {
            s.venueID = v.id
            s.venueName = v.name
            show = s
        }
        lastColourPerFixture = [:]
    }

    // MARK: - Show files

    static let showType = UTType(filenameExtension: "lumen") ?? .json

    func newShow() {
        let panel = NSSavePanel()
        panel.title = T("New show", "Nieuwe show")
        panel.nameFieldStringValue = T("New show", "Nieuwe show") + ".lumen"
        panel.allowedContentTypes = [AppModel.showType]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var s = Show()
        s.venueID = venue?.id
        s.venueName = venue?.name ?? ""
        write(s, to: url)
        load(s, from: url)
        editMode = true
    }

    func chooseShow() {
        let panel = NSOpenPanel()
        panel.title = T("Open show", "Show openen")
        panel.allowedContentTypes = [AppModel.showType, .json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openShow(url)
    }

    func openShow(_ url: URL) {
        guard let data = try? Data(contentsOf: url),
              let s = try? JSONDecoder().decode(Show.self, from: data) else {
            recents.removeAll { $0 == url }
            saveRecents()
            return
        }
        load(s, from: url)
        if let wanted = s.venueID, wanted != venue?.id {
            let name = venues.first(where: { $0.id == wanted })?.name ?? s.venueName
            venueMismatch = name
        }
    }

    private func load(_ s: Show, from url: URL) {
        flushAutosave()
        showURL = url
        show = s
        editMode = false
        selectedColumn = 0
        colourWarning = nil
        live = Array(repeating: LiveColumn(), count: 4)
        for c in 0..<4 {
            live[c].colour = s.columns[c].colour
            live[c].colourFrom = s.columns[c].colour
            live[c].colourTo = s.columns[c].colour
        }
        armPickup()
        recents.removeAll { $0 == url }
        recents.insert(url, at: 0)
        recents = Array(recents.prefix(9))
        saveRecents()
    }

    func closeShow() {
        flushAutosave()
        show = nil
        showURL = nil
        editMode = false
        live = Array(repeating: LiveColumn(), count: 4)
    }

    private func saveRecents() {
        UserDefaults.standard.set(recents.map { $0.path }, forKey: "recents")
    }

    private func write(_ s: Show, to url: URL) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(s) { try? data.write(to: url, options: .atomic) }
    }

    private func scheduleAutosave() {
        autosaveWork?.cancel()
        guard let s = show, let url = showURL else { return }
        let work = DispatchWorkItem { [weak self] in self?.write(s, to: url) }
        autosaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func flushAutosave() {
        if let w = autosaveWork, !w.isCancelled { w.perform(); w.cancel() }
        autosaveWork = nil
    }

    // MARK: - Editing columns

    func setColour(_ c: Int, _ rgb: RGB) {
        guard show != nil else { return }
        show!.columns[c].colour = rgb
        live[c].lastTouched = Date()
        if let s = ColourCheck.suggestion(for: rgb) {
            colourWarning = ColourWarning(column: c, text: s.name, suggestion: s.colour)
        } else if colourWarning?.column == c {
            colourWarning = nil
        }
    }

    func setFixtures(_ c: Int, _ numbers: [Int]) {
        guard show != nil else { return }
        show!.columns[c].fixtures = Array(Set(numbers)).sorted()
    }

    func rename(_ c: Int, _ name: String) {
        guard show != nil else { return }
        show!.columns[c].name = name
    }

    // MARK: - Controls (from screen or MIDI)

    /// Screen controls only work when no PBF4 is connected (otherwise the screen mirrors it).
    var screenControlsEnabled: Bool { !gridConnected }

    func setFader(_ c: Int, _ v: Double) {
        live[c].target = min(max(v, 0), 1)
        live[c].lastTouched = Date()
    }

    func setKnob(_ c: Int, _ v: Double) {
        guard show != nil else { return }
        let seconds = (min(max(v, 0), 1) * 20 * 10).rounded() / 10
        if show!.columns[c].fade != seconds { show!.columns[c].fade = seconds }
    }

    func setButton(_ c: Int, _ down: Bool) {
        live[c].flash = down
        if down { live[c].lastTouched = Date() }
    }

    func toggleBlackout() { blackout.toggle() }

    private func armPickup() {
        for c in 0..<4 {
            live[c].faderArmed = true
            live[c].knobArmed = true
            live[c].lastFaderMIDI = nil
            live[c].lastKnobMIDI = nil
        }
    }

    /// True when the physical control may take over (it reached or crossed the current value).
    private func pickedUp(_ armed: inout Bool, _ last: inout Double?, value v: Double, current: Double) -> Bool {
        if !armed { last = v; return true }
        if abs(v - current) < 0.03 { armed = false }
        else if let p = last, (p - current) * (v - current) <= 0 { armed = false }
        last = v
        return !armed
    }

    // MARK: - MIDI

    private static let defaultBindings: [ControlID: MIDIBinding] = {
        var d: [ControlID: MIDIBinding] = [:]
        for c in 0..<4 {
            d[ControlID(kind: .knob, column: c)] = MIDIBinding(channel: 0, number: UInt8(32 + c), isNote: false)
            d[ControlID(kind: .fader, column: c)] = MIDIBinding(channel: 0, number: UInt8(36 + c), isNote: false)
            d[ControlID(kind: .button, column: c)] = MIDIBinding(channel: 0, number: UInt8(40 + c), isNote: false)
        }
        return d
    }()

    private func loadBindings() {
        if let data = UserDefaults.standard.data(forKey: "bindings"),
           let list = try? JSONDecoder().decode([BindingEntry].self, from: data) {
            var d: [ControlID: MIDIBinding] = [:]
            for e in list { d[e.control] = e.binding }
            bindings = d
        } else {
            bindings = AppModel.defaultBindings
        }
    }

    private func saveBindings() {
        let list = bindings.map { BindingEntry(control: $0.key, binding: $0.value) }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: "bindings") }
    }

    func resetBindings() {
        bindings = AppModel.defaultBindings
        saveBindings()
    }

    private func handleMIDI(_ b: MIDIBinding, _ v: Double) {
        lastMIDI = b.label + " → \(Int(v * 127))"
        if let control = learning {
            if b.isNote && v == 0 { return }           // ignore the release while learning
            for (k, existing) in bindings where existing == b { bindings[k] = nil }
            bindings[control] = b
            learning = nil
            saveBindings()
            return
        }
        guard let control = bindings.first(where: { $0.value == b })?.key, show != nil else { return }
        let c = control.column
        switch control.kind {
        case .fader:
            var L = live[c]
            let current = L.target
            if pickedUp(&L.faderArmed, &L.lastFaderMIDI, value: v, current: current) {
                L.target = v
                L.lastTouched = Date()
            }
            live[c] = L
        case .knob:
            var L = live[c]
            let current = show!.columns[c].fade / 20
            if pickedUp(&L.knobArmed, &L.lastKnobMIDI, value: v, current: current) {
                live[c] = L
                setKnob(c, v)
            } else {
                live[c] = L
            }
        case .button:
            setButton(c, v > 0.5)
        }
    }

    // MARK: - Engine (40 times per second)

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(lastTick), 0.2)
        lastTick = now
        dmx.connectIfNeeded()
        guard let s = show else {
            if dmx.isOpen { dmx.send([UInt8](repeating: 0, count: 512)) }
            return
        }

        var next = live
        for c in 0..<4 {
            let col = s.columns[c]
            var L = next[c]
            // Level follows the fader over the fade time (both directions).
            if col.fade <= 0.05 {
                L.level = L.target
            } else {
                let step = dt / col.fade
                if L.level < L.target { L.level = min(L.target, L.level + step) }
                else if L.level > L.target { L.level = max(L.target, L.level - step) }
            }
            // Colour fades to a new colour over the fade time.
            if col.colour != L.colourTo {
                L.colourFrom = L.colour
                L.colourTo = col.colour
                L.colourStart = now
                L.colourDuration = col.fade
            }
            let t = L.colourDuration <= 0.05 ? 1 : now.timeIntervalSince(L.colourStart) / L.colourDuration
            L.colour = L.colourFrom.mixed(with: L.colourTo, t)
            next[c] = L
        }
        if !next.elementsEqual(live, by: { $0.level == $1.level && $0.colour == $1.colour && $0.target == $1.target && $0.flash == $1.flash }) {
            live = next
        }

        dmx.send(buildFrame(s))

        // PBF4 LEDs above the faders: the column's colour.
        let leds = s.columns.map { $0.colour }
        if gridConnected && (leds != lastLEDs || now.timeIntervalSince(lastLEDSend) > 2) {
            midi.sendLEDs(leds)
            lastLEDs = leds
            lastLEDSend = now
        }
    }

    /// Effective level of a column: the button gives 100% while held.
    func effectiveLevel(_ c: Int) -> Double { live[c].flash ? 1 : live[c].level }

    private func buildFrame(_ s: Show) -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: 512)
        guard !blackout, let v = venue else { return frame }
        for f in v.fixtures {
            var level = 0.0
            var colour: RGB?
            var newest = Date.distantPast
            for c in 0..<4 where s.columns[c].fixtures.contains(f.number) {
                let eff = effectiveLevel(c)
                level = max(level, eff)                      // highest level wins
                if eff > 0 && live[c].lastTouched >= newest { // last touched sets the colour
                    newest = live[c].lastTouched
                    colour = live[c].colour
                }
            }
            let rgb = colour ?? lastColourPerFixture[f.number] ?? .white
            lastColourPerFixture[f.number] = rgb
            write(f, level: level, colour: rgb, into: &frame)
        }
        return frame
    }

    private func write(_ f: Fixture, level: Double, colour: RGB, into frame: inout [UInt8]) {
        let p = f.profile
        let hasDimmer = p.channels.contains(.dimmer)
        let scale = hasDimmer ? 1.0 : level
        var r = colour.r, g = colour.g, b = colour.b, w = 0.0
        if p.channels.contains(.white) {
            w = min(r, g, b)
            r -= w; g -= w; b -= w
        }
        func byte(_ x: Double) -> UInt8 { UInt8(min(255, max(0, Int((x * 255).rounded())))) }
        for (i, role) in p.channels.enumerated() {
            let ch = f.address - 1 + i
            guard ch >= 0 && ch < 512 else { continue }
            switch role {
            case .dimmer: frame[ch] = byte(level)
            case .red: frame[ch] = byte(r * scale)
            case .green: frame[ch] = byte(g * scale)
            case .blue: frame[ch] = byte(b * scale)
            case .white: frame[ch] = byte(w * scale)
            case .amber, .lime: frame[ch] = 0
            case .strobe: frame[ch] = 0
            case .output: frame[ch] = byte(level)
            }
        }
    }
}

private struct BindingEntry: Codable {
    var control: ControlID
    var binding: MIDIBinding
}
