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
    case dimmer, red, green, blue, white, amber, lime, strobe, output
}

struct Profile: Identifiable, Hashable {
    let id: String
    let name: String
    let channels: [ChannelRole]

    var footprint: Int { channels.count }
    var hasColour: Bool { channels.contains(.red) }

    static let all: [Profile] = [
        Profile(id: "rgb3", name: "RGB (3 ch)", channels: [.red, .green, .blue]),
        Profile(id: "rgbw4", name: "RGBW (4 ch)", channels: [.red, .green, .blue, .white]),
        Profile(id: "drgb4", name: "Dimmer + RGB (4 ch)", channels: [.dimmer, .red, .green, .blue]),
        Profile(id: "drgbw5", name: "Dimmer + RGBW (5 ch)", channels: [.dimmer, .red, .green, .blue, .white]),
        Profile(id: "drgbws6", name: "Dimmer + RGBW + Strobe (6 ch)", channels: [.dimmer, .red, .green, .blue, .white, .strobe]),
        Profile(id: "rgbwds6", name: "RGBW + Dimmer + Strobe (6 ch)", channels: [.red, .green, .blue, .white, .dimmer, .strobe]),
        Profile(id: "drgbal6", name: "Dimmer + RGB + Amber + Lime (6 ch)", channels: [.dimmer, .red, .green, .blue, .amber, .lime]),
        Profile(id: "dim1", name: "Dimmer only (1 ch)", channels: [.dimmer]),
        Profile(id: "out1", name: "Fog / effect (1 ch)", channels: [.output]),
    ]

    static func find(_ id: String) -> Profile {
        all.first { $0.id == id } ?? all[3]
    }
}

// MARK: - Venue (stays on this Mac)

struct Fixture: Codable, Identifiable, Equatable {
    var id = UUID()
    var number: Int
    var name: String
    var group: String
    var profileID: String
    var address: Int  // 1...512

    var profile: Profile { Profile.find(profileID) }
    var lastAddress: Int { address + profile.footprint - 1 }
}

struct Venue: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var fixtures: [Fixture] = []

    var groups: [String] {
        var seen: [String] = []
        for f in fixtures.sorted(by: { $0.number < $1.number }) where !seen.contains(f.group) {
            seen.append(f.group)
        }
        return seen
    }

    func fixture(_ id: UUID) -> Fixture? { fixtures.first { $0.id == id } }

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

// MARK: - Show file (one per event)

struct Column: Codable, Equatable {
    var name: String
    var colour: RGB = .white
    var fade: Double = 2          // seconds, 0...20
    var fixtures: [Int] = []      // fixture numbers in the venue
}

struct Show: Codable, Equatable {
    var version = 1
    var venueID: UUID?
    var venueName: String = ""
    var columns: [Column] = (1...4).map { Column(name: T("Column \($0)", "Kolom \($0)")) }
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
        if v >= 0.75 { return nil }                      // bright enough: fine
        if s < 0.2 {                                      // grey / black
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
