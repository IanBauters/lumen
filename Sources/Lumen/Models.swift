import Foundation
import AppKit

// MARK: - Colour

struct RGB: Codable, Equatable {
    var r: Double
    var g: Double
    var b: Double

    static let white = RGB(r: 1, g: 1, b: 1)
    static let black = RGB(r: 0, g: 0, b: 0)

    var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
    }

    init(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? color
        self.init(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }

    func mixed(with other: RGB, _ t: Double) -> RGB {
        let k = min(max(t, 0), 1)
        return RGB(r: r + (other.r - r) * k, g: g + (other.g - g) * k, b: b + (other.b - b) * k)
    }

    /// Hue/saturation/brightness, 0...1 each.
    var hsb: (h: Double, s: Double, b: Double) {
        let c = nsColor
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return (Double(h), Double(s), Double(v))
    }

    static func fromHSB(h: Double, s: Double, b: Double) -> RGB {
        RGB(NSColor(hue: h, saturation: s, brightness: b, alpha: 1))
    }
}

// MARK: - Fixture profiles (generic until the exact models are known)

enum ChannelRole: String, Codable {
    case dimmer, dimmerFine, red, green, blue, white, amber, lime, strobe, output
    case redFine, greenFine, blueFine, whiteFine, outputFine   // low byte of a 16-bit value
    case zero        // a function channel that must stay at 0 (e.g. "0–50 = plain DMX dimming")
}

struct Profile: Identifiable, Hashable {
    let id: String
    let name: String
    let channels: [ChannelRole]
    /// For an 8-bit mode of a lamp that also has a 16-bit mode: the id of that 16-bit mode.
    var sixteenBitMode: String? = nil

    var footprint: Int { channels.count }
    /// True when every brightness and colour channel of this mode has a fine channel.
    var isSixteenBit: Bool {
        let pairs: [(ChannelRole, ChannelRole)] = [(.dimmer, .dimmerFine), (.red, .redFine), (.green, .greenFine),
                                                   (.blue, .blueFine), (.white, .whiteFine), (.output, .outputFine)]
        let used = pairs.filter { channels.contains($0.0) }
        return !used.isEmpty && used.allSatisfy { channels.contains($0.1) }
    }
    /// True when Lumen can make finer steps by splitting the level over the dimmer and the colour channels.
    var canSplitLevel: Bool {
        channels.contains(.dimmer) && !channels.contains(.dimmerFine)
            && (channels.contains(.red) || channels.contains(.white))
    }
    var hasColour: Bool { channels.contains(.red) }
    /// For a known lamp: its model name without the mode, e.g. "BT-Theatre 50WW".
    var lampName: String? {
        guard let r = name.range(of: " · ") else { return nil }
        var lamp = String(name[..<r.lowerBound])
        for brand in ["Briteq ", "Algam "] where lamp.hasPrefix(brand) { lamp.removeFirst(brand.count) }
        return lamp
    }

    /// Real lamps whose DMX charts we know. Shown first in Edit venue.
    static let known: [Profile] = [
        Profile(id: "bt50ww-1", name: "Briteq BT-Theatre 50WW · 1CH (8b)", channels: [.dimmer], sixteenBitMode: "bt50ww-2f"),
        Profile(id: "bt50ww-2", name: "Briteq BT-Theatre 50WW · 2CH (8b)", channels: [.dimmer, .strobe], sixteenBitMode: "bt50ww-3f"),
        Profile(id: "bt50ww-2f", name: "Briteq BT-Theatre 50WW · 2CH (16b)", channels: [.dimmer, .dimmerFine]),
        Profile(id: "bt50ww-3f", name: "Briteq BT-Theatre 50WW · 3CH (16b)", channels: [.dimmer, .dimmerFine, .strobe]),
        // CH7 Fade/Jump/Sound: 0–50 = plain dimming, so it stays 0. CH8 speed/mic stays 0.
        Profile(id: "slimpar1210q-8", name: "Algam Slimpar 1210 Quad · 8CH",
                channels: [.dimmer, .red, .green, .blue, .white, .strobe, .zero, .zero]),
    ]

    /// Generic channel layouts for lamps we don't know yet.
    static let generic: [Profile] = [
        Profile(id: "rgb3", name: "RGB (3 ch)", channels: [.red, .green, .blue]),
        Profile(id: "rgbw4", name: "RGBW (4 ch)", channels: [.red, .green, .blue, .white]),
        Profile(id: "drgb4", name: "Dimmer + RGB (4 ch)", channels: [.dimmer, .red, .green, .blue]),
        Profile(id: "drgbw5", name: "Dimmer + RGBW (5 ch)", channels: [.dimmer, .red, .green, .blue, .white]),
        Profile(id: "drgbws6", name: "Dimmer + RGBW + Strobe (6 ch)", channels: [.dimmer, .red, .green, .blue, .white, .strobe]),
        Profile(id: "rgbwds6", name: "RGBW + Dimmer + Strobe (6 ch)", channels: [.red, .green, .blue, .white, .dimmer, .strobe]),
        Profile(id: "drgbal6", name: "Dimmer + RGB + Amber + Lime (6 ch)", channels: [.dimmer, .red, .green, .blue, .amber, .lime]),
        Profile(id: "dim1", name: "Dimmer only (1 ch)", channels: [.dimmer]),
        Profile(id: "out1", name: "Fog / effect (1 ch)", channels: [.output]),
        // 16-bit layouts (coarse, then fine)
        Profile(id: "dim16", name: "Dimmer 16-bit (2 ch)", channels: [.dimmer, .dimmerFine]),
        Profile(id: "d16rgbw6", name: "Dimmer 16-bit + RGBW (6 ch)",
                channels: [.dimmer, .dimmerFine, .red, .green, .blue, .white]),
        Profile(id: "rgbw16-8", name: "RGBW 16-bit (8 ch)",
                channels: [.red, .redFine, .green, .greenFine, .blue, .blueFine, .white, .whiteFine]),
        Profile(id: "d16rgbw16-10", name: "Dimmer 16-bit + RGBW 16-bit (10 ch)",
                channels: [.dimmer, .dimmerFine, .red, .redFine, .green, .greenFine, .blue, .blueFine, .white, .whiteFine]),
        Profile(id: "out16", name: "Fog / effect 16-bit (2 ch)", channels: [.output, .outputFine]),
    ]

    static let all: [Profile] = known + generic

    static func find(_ id: String) -> Profile {
        all.first { $0.id == id } ?? generic.first { $0.id == "drgbw5" }!
    }
}

// MARK: - Venue (stays on this Mac)

/// One light. The order of `Venue.fixtures` is the order of the DMX cable.
struct Fixture: Codable, Identifiable, Equatable {
    var id = UUID()
    var number: Int
    var name: String
    var row: String          // which bar it hangs on
    var profileID: String
    var address: Int         // 1...512
    /// Finer steps on 8-bit lamps: split the level over dimmer and colour channels. On by default.
    var fineSteps = true

    var profile: Profile { Profile.find(profileID) }
    var lastAddress: Int { address + profile.footprint - 1 }
    var addressText: String { String(format: "%03d", address) }

    init(number: Int, name: String, row: String, profileID: String, address: Int) {
        self.number = number
        self.name = name
        self.row = row
        self.profileID = profileID
        self.address = address
    }

    enum CodingKeys: String, CodingKey { case id, number, name, row, group, profileID, address, fineSteps }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        number = try c.decodeIfPresent(Int.self, forKey: .number) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        // 0.1 called the row "group"
        row = try c.decodeIfPresent(String.self, forKey: .row)
            ?? c.decodeIfPresent(String.self, forKey: .group) ?? ""
        profileID = try c.decodeIfPresent(String.self, forKey: .profileID) ?? "drgbw5"
        address = try c.decodeIfPresent(Int.self, forKey: .address) ?? 1
        fineSteps = try c.decodeIfPresent(Bool.self, forKey: .fineSteps) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(number, forKey: .number)
        try c.encode(name, forKey: .name)
        try c.encode(row, forKey: .row)
        try c.encode(profileID, forKey: .profileID)
        try c.encode(address, forKey: .address)
        try c.encode(fineSteps, forKey: .fineSteps)
    }
}

struct Venue: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// Bars as seen from the computer, nearest first.
    var rows: [String] = []
    /// Bars where the cable runs right to left (seen from the computer).
    var reversedRows: [String] = []
    /// In cable order: from the ENTTEC outwards.
    var fixtures: [Fixture] = []

    init(name: String) { self.name = name }

    enum CodingKeys: String, CodingKey { case id, name, rows, reversedRows, fixtures }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        fixtures = try c.decodeIfPresent([Fixture].self, forKey: .fixtures) ?? []
        rows = try c.decodeIfPresent([String].self, forKey: .rows) ?? []
        reversedRows = try c.decodeIfPresent([String].self, forKey: .reversedRows) ?? []
        normaliseRows()
    }

    /// Every fixture's row exists in `rows`; empty rows names become "Bar".
    mutating func normaliseRows() {
        for i in fixtures.indices where fixtures[i].row.trimmingCharacters(in: .whitespaces).isEmpty {
            fixtures[i].row = rows.first ?? T("Bar 1", "Balk 1")
        }
        for f in fixtures where !rows.contains(f.row) { rows.append(f.row) }
    }

    func fixture(number: Int) -> Fixture? { fixtures.first { $0.number == number } }

    /// Fixtures on one bar, left to right (= the order they are met along the cable on that bar).
    func fixtures(inRow row: String) -> [Fixture] { fixtures.filter { $0.row == row } }

    /// Plain-language problems with the patch.
    var patchProblems: [String] {
        var out: [String] = []
        let sorted = fixtures.sorted { $0.address < $1.address }
        for f in sorted {
            if f.address < 1 {
                out.append(T("\(f.name) has no valid address.", "\(f.name) heeft geen geldig adres."))
            }
            if f.lastAddress > 512 {
                out.append(T("\(f.name) runs past channel 512.", "\(f.name) loopt voorbij kanaal 512."))
            }
        }
        for i in 0..<sorted.count {
            for j in (i + 1)..<sorted.count {
                let a = sorted[i], b = sorted[j]
                if b.address <= a.lastAddress {
                    out.append(T("\(a.name) and \(b.name) overlap on channels \(b.address)–\(min(a.lastAddress, b.lastAddress)).",
                                 "\(a.name) en \(b.name) overlappen op kanalen \(b.address)–\(min(a.lastAddress, b.lastAddress))."))
                }
            }
        }
        var numbers: [Int: Int] = [:]
        for f in fixtures { numbers[f.number, default: 0] += 1 }
        for (n, c) in numbers.sorted(by: { $0.key < $1.key }) where c > 1 {
            out.append(T("Number \(n) is used \(c) times.", "Nummer \(n) wordt \(c) keer gebruikt."))
        }
        return out
    }
}

// MARK: - Show (one per event, a package with the audio inside)

/// What the knobs do in a show: set the fade time, or pick one of 12 colours (static show).
enum KnobMode: String, Codable { case fade, colour }

/// The 12 knob colours, from fully left to fully right. White first, then one step per colour family.
enum KnobColours {
    static let all: [(en: String, nl: String, rgb: RGB)] = [
        ("White", "Wit", RGB(r: 1, g: 1, b: 1)),
        ("Red", "Rood", RGB(r: 1, g: 0, b: 0)),
        ("Orange", "Oranje", RGB(r: 1, g: 0.45, b: 0)),
        ("Yellow", "Geel", RGB(r: 1, g: 0.85, b: 0)),
        ("Lime", "Limoen", RGB(r: 0.55, g: 1, b: 0)),
        ("Green", "Groen", RGB(r: 0, g: 1, b: 0)),
        ("Teal", "Zeegroen", RGB(r: 0, g: 1, b: 0.55)),
        ("Cyan", "Cyaan", RGB(r: 0, g: 0.9, b: 1)),
        ("Sky blue", "Hemelsblauw", RGB(r: 0, g: 0.5, b: 1)),
        ("Blue", "Blauw", RGB(r: 0, g: 0, b: 1)),
        ("Purple", "Paars", RGB(r: 0.55, g: 0, b: 1)),
        ("Pink", "Roze", RGB(r: 1, g: 0, b: 0.7)),
    ]
    static var count: Int { all.count }
    static func name(_ i: Int) -> String { let c = all[max(0, min(count - 1, i))]; return T(c.en, c.nl) }
    static func rgb(_ i: Int) -> RGB { all[max(0, min(count - 1, i))].rgb }
    /// Knob position 0...1 → colour step.
    static func index(for v: Double) -> Int { min(count - 1, max(0, Int(v * Double(count)))) }
    /// Centre of a step, as a knob position 0...1.
    static func position(_ i: Int) -> Double { (Double(i) + 0.5) / Double(count) }
}

struct Column: Codable, Equatable {
    var colour: RGB = .white
    var fade: Double = 0          // seconds, 0...20 (0 = instant)
    var fixtures: [Int] = []      // fixture numbers in the venue
    var knobColour = 0            // step 0...11 when the show's knobs pick colours

    init() {}

    enum CodingKeys: String, CodingKey { case colour, fade, fixtures, knobColour }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        colour = try c.decodeIfPresent(RGB.self, forKey: .colour) ?? .white
        fade = try c.decodeIfPresent(Double.self, forKey: .fade) ?? 0
        fixtures = try c.decodeIfPresent([Int].self, forKey: .fixtures) ?? []
        knobColour = try c.decodeIfPresent(Int.self, forKey: .knobColour) ?? 0
    }
}

enum CueKind: String, Codable { case file, silence }

struct Cue: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: CueKind
    var name: String
    var fileName: String = ""        // inside the show's Audio folder
    var duration: Double = 0         // seconds (file length, or the silence fade)
    var loop = false
    var stopOnNextGO = false

    static func silence(_ seconds: Double = 3) -> Cue {
        Cue(kind: .silence, name: T("Silence", "Stilte"), duration: seconds)
    }
}

struct Show: Codable, Equatable {
    var version = 2
    var venueID: UUID?
    var venueName: String = ""
    var columns: [Column] = (1...4).map { _ in Column() }
    var cues: [Cue] = []
    var stopFade: Double = 1.0       // Esc / STOP fade, seconds
    var audioDevice: String?         // CoreAudio device UID, nil = system default
    var knobMode: KnobMode = .fade

    init() {}

    enum CodingKeys: String, CodingKey { case version, venueID, venueName, columns, cues, stopFade, audioDevice, knobMode }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        venueID = try c.decodeIfPresent(UUID.self, forKey: .venueID)
        venueName = try c.decodeIfPresent(String.self, forKey: .venueName) ?? ""
        knobMode = try c.decodeIfPresent(KnobMode.self, forKey: .knobMode) ?? .fade
        columns = try c.decodeIfPresent([Column].self, forKey: .columns) ?? []
        while columns.count < 4 { columns.append(Column()) }
        if columns.count > 4 { columns = Array(columns.prefix(4)) }
        cues = try c.decodeIfPresent([Cue].self, forKey: .cues) ?? []
        stopFade = try c.decodeIfPresent(Double.self, forKey: .stopFade) ?? 1.0
        audioDevice = try c.decodeIfPresent(String.self, forKey: .audioDevice)
    }
}

/// Show + its venue in one file, for a headless player (Raspberry Pi) later.
struct PlayerExport: Codable {
    var format = "lumen-player"
    var version = 1
    var show: Show
    var venue: Venue
}

// MARK: - Helpers

/// "1-8, 12" <-> [1,2,...,8,12]
enum NumberRange {
    static func format(_ numbers: [Int]) -> String {
        let list = Array(Set(numbers)).sorted()
        var parts: [String] = []
        var i = 0
        while i < list.count {
            var j = i
            while j + 1 < list.count && list[j + 1] == list[j] + 1 { j += 1 }
            parts.append(i == j ? "\(list[i])" : "\(list[i])-\(list[j])")
            i = j + 1
        }
        return parts.joined(separator: ", ")
    }

    static func parse(_ text: String) -> [Int] {
        var out: [Int] = []
        let cleaned = text.replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: " t/m ", with: "-")
            .replacingOccurrences(of: " thru ", with: "-")
        for chunk in cleaned.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "+" }) {
            let piece = chunk.trimmingCharacters(in: .whitespaces)
            let ends = piece.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
            if ends.count == 2, let a = Int(ends[0]), let b = Int(ends[1]) {
                out.append(contentsOf: min(a, b)...max(a, b))
            } else if let n = Int(piece) {
                out.append(n)
            }
        }
        return Array(Set(out)).sorted()
    }
}

/// Colours light can't make (dark or greyish ones). Returns the closest colour that works, or nil.
enum ColourCheck {
    static func suggestion(for c: RGB) -> (name: String, colour: RGB)? {
        let (h, s, v) = c.hsb
        if v >= 0.75 { return nil }
        if s < 0.2 {
            return (T("Grey and black can't be made with light. Closest: white — lower the dimmer for less light.",
                      "Grijs en zwart kan je niet maken met licht. Dichtstbij: wit — zet de dimmer lager voor minder licht."),
                    .white)
        }
        let fixed = RGB.fromHSB(h: h, s: max(s, 0.5), b: 1)
        let isBrownish = h > 0.02 && h < 0.14
        let what = isBrownish ? T("Brown", "Bruin") : T("This dark colour", "Deze donkere kleur")
        return (T("\(what) can't be made with light: it will look like the bright version. Use that and lower the dimmer instead.",
                  "\(what) kan je niet maken met licht: het ziet eruit als de felle versie. Gebruik die en zet de dimmer lager."),
                fixed)
    }
}

func formatTime(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return "\(s / 60):" + String(format: "%02d", s % 60)
}
