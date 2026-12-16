import SwiftUI

/// Lights page, right-hand side: the DMX map. Click lights to put them in the selected column.
struct DMXMapPanel: View {
    @EnvironmentObject var model: AppModel
    @State private var showAdvanced = false
    @State private var numbersText = ""

    var body: some View {
        let c = model.selectedColumn
        let chosen = model.show?.columns[c].fixtures ?? []
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(T("Click the lights for this column", "Klik de lampen voor deze kolom aan"))
                    .font(.system(size: 14))
                Spacer()
                Text(T("\(chosen.count) chosen", "\(chosen.count) gekozen"))
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }

            if let v = model.venue, let s = model.show {
                if v.fixtures.isEmpty {
                    VStack(spacing: 8) {
                        Spacer()
                        Text(T("This venue has no lights yet.", "Deze zaal heeft nog geen lampen."))
                            .font(.system(size: 14))
                        Text(T("Add them with “Edit venue…” at the bottom.", "Voeg ze toe met “Zaal bewerken…” onderaan."))
                            .font(.system(size: 12)).foregroundStyle(Theme.muted)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.075)))
                } else {
                    DMXMap(venue: v, show: s, column: c, connected: model.dmxConnected) { n in
                        model.toggleFixture(c, n)
                    }
                    .frame(maxHeight: .infinity)
                }
            }

            HStack(spacing: 8) {
                chip(T("All", "Alles")) { model.setFixtures(c, model.venue?.fixtures.map { $0.number } ?? []) }
                chip(T("None", "Geen")) { model.setFixtures(c, []) }
                Spacer()
                Toggle(T("Pulse in the room", "Pulseren in de zaal"), isOn: $model.pulseInRoom)
                    .toggleStyle(.switch).controlSize(.small)
                    .font(.system(size: 12))
                Button(T("Advanced…", "Geavanceerd…")) {
                    numbersText = NumberRange.format(chosen)
                    showAdvanced = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
                .popover(isPresented: $showAdvanced, arrowEdge: .bottom) { advanced }
            }

            Text(T("Seen from the computer: the nearest bar is at the bottom. The line is the DMX cable, arrows show the direction. A small dot means the light is also in another column.",
                   "Gezien vanaf de computer: de dichtste balk staat onderaan. De lijn is de DMX-kabel, pijltjes tonen de richting. Een bolletje betekent dat de lamp ook in een andere kolom zit."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Light numbers for column \(model.selectedColumn + 1)", "Lampnummers voor kolom \(model.selectedColumn + 1)"))
                .font(.system(size: 13, weight: .semibold))
            TextField(T("e.g. 1-8, 12", "bv. 1-8, 12"), text: $numbersText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
                .onSubmit(apply)
            HStack {
                Spacer()
                Button(T("Apply", "Toepassen"), action: apply).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }

    private func apply() {
        let valid = Set(model.venue?.fixtures.map { $0.number } ?? [])
        model.setFixtures(model.selectedColumn, NumberRange.parse(numbersText).filter { valid.contains($0) })
        showAdvanced = false
    }

    private func chip(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12))
                .padding(.horizontal, 13).frame(height: 28)
                .background(Capsule().fill(Theme.field))
                .overlay(Capsule().stroke(Color.white.opacity(0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The map itself: bars from near (bottom) to far (top), the ENTTEC at the bottom, the cable as a hairline.
struct DMXMap: View {
    let venue: Venue
    let show: Show
    let column: Int
    let connected: Bool
    let toggle: (Int) -> Void

    private struct Layout {
        var points: [Int: CGPoint] = [:]       // fixture number → centre
        var rowY: [(String, CGFloat)] = []
        var enttec: CGPoint = .zero
        var node = CGSize(width: 40, height: 26)
    }

    var body: some View {
        GeometryReader { geo in
            let L = layout(geo.size)
            let colour = show.columns[column].colour.color
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    // dotted grid
                    let dot = Path(ellipseIn: CGRect(x: 0, y: 0, width: 1.6, height: 1.6))
                    var y: CGFloat = 6
                    while y < size.height {
                        var x: CGFloat = 6
                        while x < size.width {
                            ctx.fill(dot.offsetBy(dx: x, dy: y), with: .color(Color(white: 0.2)))
                            x += 12
                        }
                        y += 12
                    }
                    // cable + arrows
                    let (cable, arrows) = cablePath(L)
                    ctx.stroke(cable, with: .color(Color(white: 0.72).opacity(0.75)), lineWidth: 0.6)
                    for (p, angle) in arrows {
                        var tri = Path()
                        tri.move(to: CGPoint(x: 3.5, y: 0))
                        tri.addLine(to: CGPoint(x: -2.5, y: -3))
                        tri.addLine(to: CGPoint(x: -2.5, y: 3))
                        tri.closeSubpath()
                        let t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: angle)
                        ctx.fill(tri.applying(t), with: .color(Color(white: 0.84)))
                    }
                }

                Text(T("BACK OF THE ROOM", "ACHTERAAN IN DE ZAAL"))
                    .font(.system(size: 9)).tracking(1.4)
                    .foregroundStyle(Color(white: 0.42))
                    .frame(width: geo.size.width)
                    .position(x: geo.size.width / 2, y: 12)

                ForEach(L.rowY, id: \.0) { row, y in
                    Text(row.uppercased())
                        .font(.system(size: 9)).tracking(0.8)
                        .foregroundStyle(Color(white: 0.55))
                        .position(x: geo.size.width / 2, y: y - L.node.height / 2 - 11)
                }

                ForEach(venue.fixtures) { f in
                    if let p = L.points[f.number] {
                        node(f, colour: colour, size: L.node)
                            .position(p)
                    }
                }

                HStack(spacing: 6) {
                    Circle().fill(connected ? Theme.green : Theme.red).frame(width: 7, height: 7)
                    Text("ENTTEC DMX USB Pro").font(.system(size: 11))
                }
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.14)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color(white: 0.3)))
                .position(L.enttec)
            }
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.075)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(white: 0.17)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Nodes

    private func node(_ f: Fixture, colour: Color, size: CGSize) -> some View {
        let on = show.columns[column].fixtures.contains(f.number)
        let others: [Color] = (0..<4).compactMap { k in
            k != column && show.columns[k].fixtures.contains(f.number) ? show.columns[k].colour.color : nil
        }
        return Button { toggle(f.number) } label: {
            Text(f.addressText)
                .font(.system(size: size.width < 34 ? 9 : 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(on ? Color.white : Color(white: 0.72))
                .frame(width: size.width, height: size.height)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 7).fill(Color(white: 0.105))
                        RoundedRectangle(cornerRadius: 7).fill(on ? colour.opacity(0.24) : Color.clear)
                    }
                )
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? colour : Color(white: 0.27), lineWidth: 1))
                .modifier(Pulse(active: on, colour: colour))
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 2) {
                        ForEach(0..<others.count, id: \.self) { i in
                            Circle().fill(others[i]).frame(width: 6, height: 6)
                                .overlay(Circle().stroke(Color(white: 0.075), lineWidth: 1))
                        }
                    }
                    .offset(x: 4, y: -4)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(f.name) · DMX \(f.address)–\(f.lastAddress)")
    }

    // MARK: Layout

    private func layout(_ size: CGSize) -> Layout {
        var L = Layout()
        let w = size.width, h = size.height
        L.enttec = CGPoint(x: w / 2, y: h - 24)
        let rows = venue.rows.filter { r in venue.fixtures.contains { $0.row == r } }
        let bottom = h - 92, top: CGFloat = 62
        let maxCount = rows.map { r in venue.fixtures.filter { $0.row == r }.count }.max() ?? 1
        let nodeW = max(26, min(44, (w - 24) / CGFloat(max(maxCount, 1)) - 6))
        L.node = CGSize(width: nodeW, height: 26)
        for (i, row) in rows.enumerated() {
            let y = rows.count == 1 ? bottom : bottom - (bottom - top) * CGFloat(i) / CGFloat(rows.count - 1)
            L.rowY.append((row, y))
            let members = venue.fixtures.filter { $0.row == row }
            let k = members.count
            let left = 16 + nodeW / 2, right = w - 16 - nodeW / 2
            for (j, f) in members.enumerated() {
                var x = k == 1 ? w / 2 : left + (right - left) * CGFloat(j) / CGFloat(k - 1)
                if venue.reversedRows.contains(row) { x = w - x }
                L.points[f.number] = CGPoint(x: x, y: y)
            }
        }
        return L
    }

    private func cablePath(_ L: Layout) -> (Path, [(CGPoint, CGFloat)]) {
        var path = Path()
        var arrows: [(CGPoint, CGFloat)] = []
        var prev = CGPoint(x: L.enttec.x, y: L.enttec.y - 14)
        path.move(to: prev)
        var first = true
        for f in venue.fixtures {
            guard let p = L.points[f.number] else { continue }
            let sameRow = abs(p.y - prev.y) < 1 && !first
            let c1: CGPoint, c2: CGPoint
            if sameRow {
                let mx = (prev.x + p.x) / 2
                c1 = CGPoint(x: mx, y: prev.y - 5)
                c2 = CGPoint(x: mx, y: p.y + 5)
            } else if first {
                c1 = CGPoint(x: prev.x, y: prev.y - 34)
                c2 = CGPoint(x: p.x, y: p.y + 40)
            } else {
                let out: CGFloat = p.x > L.enttec.x ? 34 : -34
                let dy = prev.y - p.y
                c1 = CGPoint(x: prev.x + out, y: prev.y - dy * 0.35)
                c2 = CGPoint(x: p.x + out, y: p.y + dy * 0.35)
            }
            path.addCurve(to: p, control1: c1, control2: c2)
            // arrow halfway, pointing along the cable
            let m = cubic(prev, c1, c2, p, 0.5)
            let d = cubicTangent(prev, c1, c2, p, 0.5)
            if sameRow {
                arrows.append((m, p.x > prev.x ? 0 : .pi))
            } else {
                arrows.append((m, atan2(d.y, d.x)))
            }
            prev = p
            first = false
        }
        return (path, arrows)
    }

    private func cubic(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        let x = u * u * u * a.x + 3 * u * u * t * b.x + 3 * u * t * t * c.x + t * t * t * d.x
        let y = u * u * u * a.y + 3 * u * u * t * b.y + 3 * u * t * t * c.y + t * t * t * d.y
        return CGPoint(x: x, y: y)
    }

    private func cubicTangent(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        let x = 3 * u * u * (b.x - a.x) + 6 * u * t * (c.x - b.x) + 3 * t * t * (d.x - c.x)
        let y = 3 * u * u * (b.y - a.y) + 6 * u * t * (c.y - b.y) + 3 * t * t * (d.y - c.y)
        return CGPoint(x: x, y: y)
    }
}

/// Selected lights slowly pulse in their column's colour.
struct Pulse: ViewModifier {
    let active: Bool
    let colour: Color
    @State private var bright = false

    func body(content: Content) -> some View {
        content
            .shadow(color: active ? colour.opacity(bright ? 0.9 : 0.2) : .clear, radius: active ? (bright ? 9 : 2) : 0)
            .brightness(active ? (bright ? 0.1 : -0.06) : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { bright = true }
            }
    }
}
