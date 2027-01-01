import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import AVFoundation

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

enum Page: String { case show, lights, audio }

final class AppModel: ObservableObject {
    static let shared = AppModel()

    // Settings
    @Published var language: Language = currentLanguage {
        didSet { currentLanguage = language; UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    @Published var openLastAtStartup: Bool = UserDefaults.standard.object(forKey: "openLast") as? Bool ?? true {
        didSet { UserDefaults.standard.set(openLastAtStartup, forKey: "openLast") }
    }
    @Published var pulseInRoom: Bool = UserDefaults.standard.object(forKey: "pulseInRoom") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pulseInRoom, forKey: "pulseInRoom") }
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
    @Published var message: String?

    // UI state
    @Published var page: Page = .show {
        didSet {
            if page != .lights { ColourPanelHelper.shared.close() }
            if page != .audio { stopPreview() }
        }
    }
    /// The column being programmed on the Lights page; nil when nothing is selected.
    @Published var selectedColumn: Int? = 0 {
        didSet { if selectedColumn == nil { ColourPanelHelper.shared.close() } }
    }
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
    @Published var activeCues: [ActiveCue] = []
    @Published var nextCue = 0
    @Published var clock = Date()          // ticks so countdowns redraw
    /// The cue being previewed on the Audio page (outside the show: no GO, no cue list change).
    @Published var previewCueID: UUID?
    private var previewPlayer: AVAudioPlayer?

    private let dmx = DMXOutput()
    private let midi = MIDIController()
    let audio = AudioPlayback()
    private var timer: Timer?
    private var lastTick = Date()
    private var lastClockPublish = Date.distantPast
    private var lastColourPerFixture: [Int: RGB] = [:]
    private var lastLEDs: [RGB] = []
    private var lastLEDSend = Date.distantPast
    private var autosaveWork: DispatchWorkItem?

    var venue: Venue? {
        venues.first { $0.id == selectedVenueID } ?? venues.first
    }

    var editing: Bool { page == .lights }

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
        audio.onChange = { [weak self] in
            guard let self else { return }
            self.activeCues = self.audio.active
        }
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
        audio.hardStop()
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
            var v = Venue(name: T("My venue", "Mijn zaal"))
            v.rows = [T("Front truss", "Voortruss")]
            venues = [v]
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
        var v = Venue(name: name)
        v.rows = [T("Front truss", "Voortruss")]
        venues.append(v)
        selectedVenueID = v.id
    }

    func updateVenue(_ v: Venue) {
        var copy = v
        copy.normaliseRows()
        if let i = venues.firstIndex(where: { $0.id == v.id }) { venues[i] = copy }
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

    // MARK: - Show files (a .lumen package: show.json + Audio folder)

    static let showType = UTType(filenameExtension: "lumen", conformingTo: .package) ?? .package

    var audioFolder: URL? { showURL?.appendingPathComponent("Audio", isDirectory: true) }

    func newShow() {
        let panel = NSSavePanel()
        panel.title = T("New show", "Nieuwe show")
        panel.nameFieldStringValue = T("New show", "Nieuwe show") + ".lumen"
        panel.allowedContentTypes = [AppModel.showType]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var s = Show()
        s.venueID = venue?.id
        s.venueName = venue?.name ?? ""
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        do {
            try fm.createDirectory(at: url.appendingPathComponent("Audio", isDirectory: true), withIntermediateDirectories: true)
        } catch {
            message = T("Couldn't create the show: \(error.localizedDescription)", "Kon de show niet maken: \(error.localizedDescription)")
            return
        }
        writeShow(s, to: url)
        load(s, from: url)
        page = .lights
    }

    func chooseShow() {
        let panel = NSOpenPanel()
        panel.title = T("Open show", "Show openen")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.pathExtension.lowercased() == "lumen" else {
            message = T("That isn't a Lumen show (.lumen).", "Dat is geen Lumen-show (.lumen).")
            return
        }
        openShow(url)
    }

    func openShow(_ url: URL) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
            recents.removeAll { $0 == url }
            saveRecents()
            return
        }
        let jsonURL = isDir.boolValue ? url.appendingPathComponent("show.json") : url
        guard let data = try? Data(contentsOf: jsonURL),
              let s = try? JSONDecoder().decode(Show.self, from: data) else {
            message = T("This show can't be read.", "Deze show kan niet gelezen worden.")
            return
        }
        if !isDir.boolValue {
            // A 0.1 show (one file): turn it into a package with an Audio folder.
            let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).converting")
            do {
                try? fm.removeItem(at: tmp)
                try fm.createDirectory(at: tmp.appendingPathComponent("Audio", isDirectory: true), withIntermediateDirectories: true)
                try data.write(to: tmp.appendingPathComponent("show.json"))
                try fm.removeItem(at: url)
                try fm.moveItem(at: tmp, to: url)
            } catch {
                message = T("Couldn't update this show to the new format.", "Kon deze show niet omzetten naar het nieuwe formaat.")
                return
            }
        }
        try? fm.createDirectory(at: url.appendingPathComponent("Audio", isDirectory: true), withIntermediateDirectories: true)
        load(s, from: url)
        if let wanted = s.venueID, wanted != venue?.id {
            let name = venues.first(where: { $0.id == wanted })?.name ?? s.venueName
            venueMismatch = name
        }
    }

    private func load(_ s: Show, from url: URL) {
        flushAutosave()
        audio.hardStop()
        showURL = url
        show = s
        page = .show
        selectedColumn = 0
        colourWarning = nil
        nextCue = 0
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
        stopPreview()
        flushAutosave()
        audio.hardStop()
        show = nil
        showURL = nil
        page = .show
        live = Array(repeating: LiveColumn(), count: 4)
    }

    var showName: String { showURL?.deletingPathExtension().lastPathComponent ?? "" }

    /// Rename the show: the .lumen package on disk gets the new name.
    func renameShow(to newName: String) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        guard let old = showURL, !name.isEmpty, name != showName else { return }
        let new = old.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension("lumen")
        if FileManager.default.fileExists(atPath: new.path) {
            message = T("There is already a show called “\(name)” in that folder.",
                        "Er staat al een show met de naam “\(name)” in die map.")
            return
        }
        flushAutosave()
        do {
            try FileManager.default.moveItem(at: old, to: new)
        } catch {
            message = T("The show could not be renamed: \(error.localizedDescription)",
                        "De show kon niet hernoemd worden: \(error.localizedDescription)")
            return
        }
        showURL = new
        recents.removeAll { $0 == old || $0 == new }
        recents.insert(new, at: 0)
        saveRecents()
    }

    private func saveRecents() {
        UserDefaults.standard.set(recents.map { $0.path }, forKey: "recents")
    }

    private func writeShow(_ s: Show, to url: URL) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(s) { try? data.write(to: url.appendingPathComponent("show.json"), options: .atomic) }
    }

    private func scheduleAutosave() {
        autosaveWork?.cancel()
        guard let s = show, let url = showURL else { return }
        let work = DispatchWorkItem { [weak self] in self?.writeShow(s, to: url) }
        autosaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func flushAutosave() {
        if let w = autosaveWork, !w.isCancelled { w.perform(); w.cancel() }
        autosaveWork = nil
    }

    /// Show + venue in one file for a headless player (Raspberry Pi) later.
    func exportForPlayer() {
        guard let s = show, let v = venue else { return }
        let panel = NSSavePanel()
        panel.title = T("Export for player", "Exporteren voor speler")
        panel.nameFieldStringValue = (showURL?.deletingPathExtension().lastPathComponent ?? "Show") + ".lumenplayer"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(PlayerExport(show: s, venue: v)) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - Editing columns

    func setColour(_ c: Int, _ rgb: RGB) {
        guard show != nil, !colourLocked(c) else { return }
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
        if colourLocked(c) {
            ColourPanelHelper.shared.close(column: c)
            if colourWarning?.column == c { colourWarning = nil }
        }
    }

    /// True when a column only holds lights that can't change colour (1-channel dimmers, fog).
    /// Its circle then stays white and can't be clicked. An empty column can still get a colour.
    func colourLocked(_ c: Int) -> Bool {
        guard let s = show, let v = venue else { return false }
        let fx = s.columns[c].fixtures.compactMap { v.fixture(number: $0) }
        return !fx.isEmpty && !fx.contains { $0.profile.hasColour }
    }

    /// The colour to show for a column: white when its lights can't change colour.
    func displayColour(_ c: Int) -> RGB {
        guard let s = show else { return .white }
        return colourLocked(c) ? .white : s.columns[c].colour
    }

    func toggleFixture(_ c: Int, _ number: Int) {
        guard let s = show else { return }
        var list = s.columns[c].fixtures
        if let i = list.firstIndex(of: number) { list.remove(at: i) } else { list.append(number) }
        setFixtures(c, list)
    }

    // MARK: - Audio cues

    func addAudioFiles() {
        guard show != nil, let folder = audioFolder else { return }
        let panel = NSOpenPanel()
        panel.title = T("Add audio files", "Audiobestanden toevoegen")
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK else { return }
        addAudioFiles(panel.urls, into: folder)
    }

    func addAudioFiles(_ urls: [URL], into folder: URL? = nil) {
        guard show != nil, let folder = folder ?? audioFolder else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for src in urls {
            var dest = folder.appendingPathComponent(src.lastPathComponent)
            var n = 2
            while fm.fileExists(atPath: dest.path) {
                dest = folder.appendingPathComponent("\(src.deletingPathExtension().lastPathComponent) \(n).\(src.pathExtension)")
                n += 1
            }
            do { try fm.copyItem(at: src, to: dest) } catch {
                message = T("Couldn't copy \(src.lastPathComponent).", "Kon \(src.lastPathComponent) niet kopiëren.")
                continue
            }
            let cue = Cue(kind: .file, name: src.deletingPathExtension().lastPathComponent,
                          fileName: dest.lastPathComponent, duration: AudioPlayback.duration(of: dest))
            show!.cues.append(cue)
        }
    }

    func addSilence() {
        guard show != nil else { return }
        show!.cues.append(.silence(3))
    }

    func deleteCue(_ id: UUID) {
        guard var s = show, let i = s.cues.firstIndex(where: { $0.id == id }) else { return }
        if previewCueID == id { stopPreview() }
        let removed = s.cues.remove(at: i)
        if removed.kind == .file, !removed.fileName.isEmpty,
           !s.cues.contains(where: { $0.fileName == removed.fileName }), let folder = audioFolder {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(removed.fileName))
        }
        if nextCue > i { nextCue -= 1 }
        show = s
    }

    func moveCue(_ id: UUID, by offset: Int) {
        guard var s = show, let i = s.cues.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard j >= 0 && j < s.cues.count else { return }
        s.cues.swapAt(i, j)
        show = s
    }

    func updateCue(_ cue: Cue) {
        guard var s = show, let i = s.cues.firstIndex(where: { $0.id == cue.id }) else { return }
        s.cues[i] = cue
        show = s
    }

    func go() {
        stopPreview()
        guard let s = show, nextCue < s.cues.count else { return }
        let cue = s.cues[nextCue]
        let url = cue.kind == .file ? audioFolder?.appendingPathComponent(cue.fileName) : nil
        audio.go(cue, number: nextCue + 1, fileURL: url, stopFade: s.stopFade, device: s.audioDevice)
        nextCue += 1
    }

    // MARK: - Preview (Audio page)

    /// Play a cue's file from the start, or stop it if it is already previewing.
    func togglePreview(_ cue: Cue) {
        if previewCueID == cue.id { stopPreview(); return }
        stopPreview()
        guard cue.kind == .file, let url = audioFolder?.appendingPathComponent(cue.fileName),
              let player = try? AVAudioPlayer(contentsOf: url) else {
            message = T("This audio file can't be played.", "Dit audiobestand kan niet afgespeeld worden.")
            return
        }
        if let device = show?.audioDevice, !device.isEmpty { player.currentDevice = device }
        player.prepareToPlay()
        player.play()
        previewPlayer = player
        previewCueID = cue.id
    }

    func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
        if previewCueID != nil { previewCueID = nil }
    }

    /// Jump within the preview, 0...1. Handy to check the ending.
    func seekPreview(_ fraction: Double) {
        guard let p = previewPlayer, p.duration > 0 else { return }
        p.currentTime = max(0, min(1, fraction)) * p.duration
        if !p.isPlaying { p.play() }
        clock = Date()
    }

    var previewTime: (elapsed: Double, total: Double) {
        guard let p = previewPlayer else { return (0, 0) }
        return (p.currentTime, p.duration)
    }

    func stopAudio() {
        audio.stopAll(fade: show?.stopFade ?? 1)
    }

    func stopCue(_ id: UUID) {
        audio.stop(id, fade: show?.stopFade ?? 1)
    }

    func setNextCue(_ index: Int) {
        guard let s = show else { return }
        nextCue = min(max(index, 0), s.cues.count)
    }

    // MARK: - Controls (from screen or MIDI)

    /// Screen controls only work when no PBF4 is connected (otherwise the screen mirrors it).
    var screenControlsEnabled: Bool { !gridConnected }

    func setFader(_ c: Int, _ v: Double) {
        live[c].target = min(max(v, 0), 1)
        live[c].lastTouched = Date()
    }

    var colourKnobs: Bool { show?.knobMode == .colour }

    func setKnobMode(_ mode: KnobMode) {
        guard show != nil, show!.knobMode != mode else { return }
        show!.knobMode = mode
        if mode == .colour {
            ColourPanelHelper.shared.close()
            colourWarning = nil
            for c in 0..<4 { show!.columns[c].colour = KnobColours.rgb(show!.columns[c].knobColour) }
        }
        armPickup()
    }

    /// Knob as colour picker: 12 fixed steps, white fully left. Instant, no pickup.
    func setKnobColour(_ c: Int, _ v: Double) {
        guard show != nil, !colourLocked(c) else { return }
        let i = KnobColours.index(for: min(max(v, 0), 1))
        guard show!.columns[c].knobColour != i || show!.columns[c].colour != KnobColours.rgb(i) else { return }
        show!.columns[c].knobColour = i
        show!.columns[c].colour = KnobColours.rgb(i)
        live[c].lastTouched = Date()
    }

    func setKnob(_ c: Int, _ v: Double) {
        guard show != nil else { return }
        if colourKnobs { setKnobColour(c, v); return }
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
        case .knob where colourKnobs:
            setKnobColour(c, v)
        case .knob:
            var L = live[c]
            let current = show!.columns[c].fade / 20
            let take = pickedUp(&L.knobArmed, &L.lastKnobMIDI, value: v, current: current)
            live[c] = L
            if take { setKnob(c, v) }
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
        if previewCueID != nil, previewPlayer?.isPlaying != true { stopPreview() }
        if (!activeCues.isEmpty || previewCueID != nil) && now.timeIntervalSince(lastClockPublish) > 0.2 {
            clock = now
            lastClockPublish = now
        }
        guard let s = show else {
            if dmx.isOpen { dmx.send([UInt8](repeating: 0, count: 512)) }
            return
        }

        var next = live
        for c in 0..<4 {
            var col = s.columns[c]
            if s.knobMode == .colour { col.fade = 0 }   // static show: everything instant
            var L = next[c]
            // Level follows the fader over the fade time (both directions).
            if col.fade <= 0.05 {
                // Small steps (a hardware fader sends only 128) glide in ~40 ms, so 16-bit lamps
                // show a smooth line. Big jumps stay instant.
                let diff = L.target - L.level
                if abs(diff) > 0.03 || abs(diff) < 0.0001 {
                    L.level = L.target
                } else {
                    L.level += diff * (1 - exp(-dt / 0.04))
                }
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

        dmx.send(buildFrame(s, now: now))

        // PBF4 LEDs above the faders: the column's colour.
        let leds = (0..<s.columns.count).map { displayColour($0) }
        let knobLEDs = (0..<s.columns.count).map { s.knobMode == .colour ? displayColour($0) : RGB.black }
        let buttonLEDs = (0..<s.columns.count).map { live[$0].flash ? displayColour($0) : RGB.black }
        let all = leds + knobLEDs + buttonLEDs
        if gridConnected && (all != lastLEDs || now.timeIntervalSince(lastLEDSend) > 2) {
            midi.sendLEDs(fader: leds, knob: knobLEDs, button: buttonLEDs)
            lastLEDs = all
            lastLEDSend = now
        }
    }

    /// Effective level of a column: the button gives 100% while held.
    func effectiveLevel(_ c: Int) -> Double { live[c].flash ? 1 : live[c].level }

    private func buildFrame(_ s: Show, now: Date) -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: 512)
        guard !blackout, let v = venue else { return frame }
        // While programming on the Lights page, the selected column's lights pulse in the room.
        let pulseColumn = (page == .lights && pulseInRoom) ? selectedColumn : nil
        let pulseSet: Set<Int> = pulseColumn.map { Set(s.columns[$0].fixtures) } ?? []
        let pulse = 0.25 + 0.75 * (0.5 + 0.5 * sin(now.timeIntervalSinceReferenceDate * 2 * .pi / 1.6))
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
            if pulseSet.contains(f.number) {
                level = pulse
                colour = displayColour(pulseColumn ?? 0)
            }
            let rgb = colour ?? lastColourPerFixture[f.number] ?? .white
            lastColourPerFixture[f.number] = rgb
            write(f, level: level, colour: rgb, into: &frame)
        }
        return frame
    }

    /// Turns one light's level and colour into DMX values.
    /// Lumen works with decimal values everywhere and rounds only here:
    /// to 16 bits where the lamp has a fine channel, to 8 bits where it has not.
    private func write(_ f: Fixture, level: Double, colour: RGB, into frame: inout [UInt8]) {
        let p = f.profile
        let hasDimmer = p.channels.contains(.dimmer)
        var r = colour.r, g = colour.g, b = colour.b, w = 0.0
        if p.channels.contains(.white) {
            w = min(r, g, b)
            r -= w; g -= w; b -= w
        }
        let level = min(1, max(0, level))
        var dimmer = level
        var scale = hasDimmer ? 1.0 : level

        // Finer steps on 8-bit lamps: the dimmer takes the rough step (rounded up),
        // the colour channels take the rest. Colour channels stay high, so the colour stays true.
        if f.fineSteps && p.canSplitLevel && level > 0 {
            let steps = (level * 255).rounded(.up)          // 1...255
            dimmer = steps / 255
            scale = (level * 255) / steps                    // (steps-1)/steps ... 1
        }

        func value(_ role: ChannelRole) -> Double {
            switch role {
            case .dimmer, .dimmerFine: return dimmer
            case .red, .redFine: return r * scale
            case .green, .greenFine: return g * scale
            case .blue, .blueFine: return b * scale
            case .white, .whiteFine: return w * scale
            case .output, .outputFine: return level
            case .amber, .lime, .strobe, .zero: return 0
            }
        }
        func fineRole(of role: ChannelRole) -> ChannelRole? {
            switch role {
            case .dimmer: return .dimmerFine
            case .red: return .redFine
            case .green: return .greenFine
            case .blue: return .blueFine
            case .white: return .whiteFine
            case .output: return .outputFine
            default: return nil
            }
        }
        func sixteen(_ x: Double) -> Int { min(65535, max(0, Int((x * 65535).rounded()))) }
        func byte(_ x: Double) -> UInt8 { UInt8(min(255, max(0, Int((x * 255).rounded())))) }

        for (i, role) in p.channels.enumerated() {
            let ch = f.address - 1 + i
            guard ch >= 0 && ch < 512 else { continue }
            switch role {
            case .dimmerFine, .redFine, .greenFine, .blueFine, .whiteFine, .outputFine:
                frame[ch] = UInt8(sixteen(value(role)) & 0xFF)
            default:
                if let fine = fineRole(of: role), p.channels.contains(fine) {
                    frame[ch] = UInt8(sixteen(value(role)) >> 8)
                } else {
                    frame[ch] = byte(value(role))
                }
            }
        }
    }
}

private struct BindingEntry: Codable {
    var control: ControlID
    var binding: MIDIBinding
}
