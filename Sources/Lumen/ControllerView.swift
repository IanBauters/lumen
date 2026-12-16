import SwiftUI

/// Digital copy of the Intech Grid PBF4. Mirrors the hardware when it's connected,
/// and works with the mouse when it isn't.
struct ControllerView: View {
    @EnvironmentObject var model: AppModel

    private let bodyWidth: CGFloat = 470
    private let inset: CGFloat = 18
    private let gap: CGFloat = 8

    var body: some View {
        VStack(spacing: 14) {
            // Colour + fade time, outside the controller
            HStack(spacing: gap) {
                ForEach(0..<4, id: \.self) { c in
                    VStack(spacing: 8) {
                        ColourCircle(column: c)
                        Text(fadeText(c))
                            .font(.system(size: 13).monospacedDigit())
                            .foregroundStyle(Theme.text)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, inset)
            .frame(width: bodyWidth)

            // The controller
            HStack(spacing: gap) {
                ForEach(0..<4, id: \.self) { c in
                    ColumnStrip(column: c)
                }
            }
            .padding(inset)
            .frame(width: bodyWidth)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(red: 0.22, green: 0.22, blue: 0.23), Color(red: 0.15, green: 0.15, blue: 0.16)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.6), radius: 24, y: 16)
            )
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(red: 0.29, green: 0.29, blue: 0.30)))

            // Live levels
            HStack(spacing: gap) {
                ForEach(0..<4, id: \.self) { c in
                    VStack(spacing: 2) {
                        Text(isOutput(c) ? T("OUTPUT", "UITGANG") : T("DIMMER", "DIMMER"))
                            .font(.system(size: 11)).foregroundStyle(Theme.muted)
                        Text("\(Int((model.effectiveLevel(c) * 100).rounded()))%")
                            .font(.system(size: 18, weight: .medium).monospacedDigit())
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, inset)
            .frame(width: bodyWidth)

            if !model.gridConnected {
                Text(T("No PBF4 connected: use the controls with the mouse.",
                       "Geen PBF4 verbonden: bedien met de muis."))
                    .font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
        }
    }

    /// A column whose lights are all fog/effect channels shows "Output" instead of "Dimmer".
    private func isOutput(_ c: Int) -> Bool {
        guard let s = model.show, let v = model.venue else { return false }
        let fx = s.columns[c].fixtures.compactMap { v.fixture(number: $0) }
        return !fx.isEmpty && fx.allSatisfy { $0.profile.channels == [.output] }
    }

    private func fadeText(_ c: Int) -> String {
        if model.colourKnobs {
            return model.colourLocked(c) ? T("White", "Wit") : KnobColours.name(model.show?.columns[c].knobColour ?? 0)
        }
        let f = model.show?.columns[c].fade ?? 0
        return f <= 0.05 ? T("Instant", "Direct") : String(format: "%.1f s", f)
    }
}

struct ColourCircle: View {
    @EnvironmentObject var model: AppModel
    let column: Int

    var body: some View {
        let locked = model.colourLocked(column)
        let colour = model.displayColour(column)
        Button {
            model.selectedColumn = column
            ColourPanelHelper.shared.open(column: column, colour: colour)
        } label: {
            Circle()
                .fill(colour.color)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(Color(red: 0.23, green: 0.23, blue: 0.24), lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!model.editing || locked || model.colourKnobs)
        .help(model.colourKnobs ? T("Turn the knob to pick the colour", "Draai aan de knop om de kleur te kiezen")
              : locked
              ? T("These lights only dim. They can't change colour.", "Deze lampen kunnen enkel dimmen, geen kleur wijzigen.")
              : model.editing ? T("Pick a colour", "Kies een kleur")
                              : T("Go to Lights to change the colour", "Ga naar Lampen om de kleur te wijzigen"))
    }
}

struct LED: View {
    let colour: Color?
    var body: some View {
        Circle()
            .fill(colour ?? Color(red: 0.08, green: 0.08, blue: 0.09))
            .frame(width: 8, height: 8)
            .shadow(color: colour ?? .clear, radius: colour == nil ? 0 : 4)
    }
}

struct ColumnStrip: View {
    @EnvironmentObject var model: AppModel
    let column: Int

    private var selected: Bool { model.editing && model.selectedColumn == column }   // nil = none selected

    var body: some View {
        let colour = model.displayColour(column)
        VStack(spacing: 10) {
            LED(colour: model.colourKnobs ? colour.color : nil)
            KnobView(column: column)
            LED(colour: colour.color)
            FaderView(column: column)
            FlashButton(column: column)   // its LED sits inside the key, like on the PBF4
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.white.opacity(0.05) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Color(red: 0.54, green: 0.54, blue: 0.56) : Color.clear))
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { if model.editing { model.selectedColumn = column } })
    }
}

struct KnobView: View {
    @EnvironmentObject var model: AppModel
    let column: Int
    @State private var dragStart: Double?

    var body: some View {
        let colourMode = model.colourKnobs
        let value = colourMode
            ? KnobColours.position(model.show?.columns[column].knobColour ?? 0)
            : (model.show?.columns[column].fade ?? 0) / 20
        ZStack {
            if colourMode {
                // 12 equal colour segments around the knob's travel, white fully left
                ForEach(0..<KnobColours.count, id: \.self) { i in
                    let n = Double(KnobColours.count)
                    let current = i == (model.show?.columns[column].knobColour ?? 0)
                    Circle()
                        .trim(from: 0.75 * Double(i) / n + 0.004, to: 0.75 * Double(i + 1) / n - 0.004)
                        .stroke(KnobColours.rgb(i).color.opacity(model.colourLocked(column) ? 0.25 : (current ? 1 : 0.7)),
                                style: StrokeStyle(lineWidth: current ? 7 : 5))
                        .rotationEffect(.degrees(135))
                        .frame(width: 62, height: 62)
                }
            } else {
                Circle().trim(from: 0, to: 0.75)
                    .stroke(Color(red: 0.23, green: 0.23, blue: 0.24), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: 62, height: 62)
                Circle().trim(from: 0, to: 0.75 * value)
                    .stroke(Color(red: 0.82, green: 0.82, blue: 0.83), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: 62, height: 62)
            }
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.29, green: 0.29, blue: 0.30), Color(red: 0.14, green: 0.14, blue: 0.15)],
                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: 30))
                .frame(width: 46, height: 46)
                .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                .overlay(
                    Capsule().fill(Color.white.opacity(0.95)).frame(width: 3, height: 10).offset(y: -15)
                        .rotationEffect(.degrees(-135 + 270 * value))
                )
        }
        .frame(width: 66, height: 66)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard model.screenControlsEnabled else { return }
                    if dragStart == nil { dragStart = value }
                    let v = (dragStart ?? value) + Double(-g.translation.height + g.translation.width) / 160
                    model.setKnob(column, v)
                }
                .onEnded { _ in dragStart = nil }
        )
        .help(colourMode ? T("Colour (drag up/down)", "Kleur (sleep omhoog/omlaag)")
                         : T("Fade time (drag up/down)", "Fadetijd (sleep omhoog/omlaag)"))
    }
}

struct FaderView: View {
    @EnvironmentObject var model: AppModel
    let column: Int
    private let height: CGFloat = 180
    private let pad: CGFloat = 10
    private let capHeight: CGFloat = 22

    var body: some View {
        let target = model.live[column].target
        let level = model.effectiveLevel(column)
        let travel = height - pad * 2 - capHeight
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 9).fill(Color(red: 0.11, green: 0.11, blue: 0.11))
            // slot
            Capsule().fill(Color(red: 0.05, green: 0.05, blue: 0.05))
                .frame(width: 4, height: height - pad * 2)
                .padding(.bottom, pad)
            // actual light level (shows the fade)
            Capsule().fill(Color(red: 0.6, green: 0.6, blue: 0.62))
                .frame(width: 4, height: max(0, (height - pad * 2) * level))
                .padding(.bottom, pad)
            // fader cap
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.35, blue: 0.37), Color(red: 0.17, green: 0.17, blue: 0.18)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.7), radius: 3, y: 2)
                Rectangle().fill(Color(red: 0.85, green: 0.85, blue: 0.85)).frame(height: 2)
            }
            .frame(width: 32, height: capHeight)
            .padding(.bottom, pad + travel * target)
        }
        .frame(width: 44, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    guard model.screenControlsEnabled else { return }
                    let y = g.location.y - pad - capHeight / 2
                    model.setFader(column, 1 - Double(y / travel))
                }
        )
    }
}

struct FlashButton: View {
    @EnvironmentObject var model: AppModel
    let column: Int
    @State private var down = false

    var body: some View {
        let pressed = model.live[column].flash
        RoundedRectangle(cornerRadius: 9)
            .fill(LinearGradient(colors: pressed
                                 ? [Color(red: 0.45, green: 0.45, blue: 0.47), Color(red: 0.3, green: 0.3, blue: 0.32)]
                                 : [Color(red: 0.24, green: 0.24, blue: 0.25), Color(red: 0.16, green: 0.16, blue: 0.17)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(red: 0.33, green: 0.33, blue: 0.35)))
            .overlay(alignment: .top) {
                Circle()
                    .fill(pressed ? model.displayColour(column).color : Color(red: 0.08, green: 0.08, blue: 0.09))
                    .frame(width: 7, height: 7)
                    .shadow(color: pressed ? model.displayColour(column).color : .clear, radius: pressed ? 4 : 0)
                    .padding(.top, 10)
            }
            .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard model.screenControlsEnabled, !down else { return }
                        down = true
                        model.setButton(column, true)
                    }
                    .onEnded { _ in
                        guard down else { return }
                        down = false
                        model.setButton(column, false)
                    }
            )
            .help(T("Full while held", "Vol zolang ingedrukt"))
    }
}


/// The controller, scaled down when the window is too small, so nothing gets pushed off screen.
struct FittedController: View {
    private let natural = CGSize(width: 480, height: 610)

    var body: some View {
        GeometryReader { geo in
            let scale = min(1, geo.size.width / natural.width, geo.size.height / natural.height)
            ControllerView()
                .frame(width: natural.width, height: natural.height)
                .scaleEffect(max(0.4, scale))
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}
