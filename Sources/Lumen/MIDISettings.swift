import SwiftUI

/// Which MIDI message each PBF4 control sends. "Learn": click, then move the control.
struct MIDISettings: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(T("MIDI controller", "MIDI-controller")).font(.system(size: 20, weight: .light))

            HStack(spacing: 10) {
                StatusDot(on: model.gridConnected, label: model.gridConnected ? T("PBF4 connected", "PBF4 verbonden") : T("PBF4 not connected", "PBF4 niet verbonden"))
                Spacer()
                Text(T("Last message: ", "Laatste bericht: ") + (model.lastMIDI.isEmpty ? "—" : model.lastMIDI))
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.muted)
            }

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text("")
                    ForEach(0..<4, id: \.self) { c in
                        Text(T("Column \(c + 1)", "Kolom \(c + 1)")).font(.system(size: 12, weight: .semibold))
                    }
                }
                ForEach(ControlKind.allCases, id: \.self) { kind in
                    GridRow {
                        Text(label(kind)).font(.system(size: 12)).foregroundStyle(Theme.muted)
                        ForEach(0..<4, id: \.self) { c in
                            cell(ControlID(kind: kind, column: c))
                        }
                    }
                }
            }

            Text(T("To link a control: click its box, then turn, slide or press that control on the PBF4.",
                   "Een bediening koppelen: klik op het vakje en draai, schuif of druk daarna op die bediening van de PBF4."))
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
            Text(T("LED colours go to the PBF4 as CC 100–111 on MIDI channel 16 (red, green, blue per column). The PBF4 needs a small script for this, which follows once the controller is here.",
                   "LED-kleuren gaan naar de PBF4 als CC 100–111 op MIDI-kanaal 16 (rood, groen, blauw per kolom). De PBF4 heeft hiervoor een klein script nodig, dat volgt zodra de controller er is."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if !model.midiSources.isEmpty {
                Text(T("MIDI devices: ", "MIDI-toestellen: ") + model.midiSources.joined(separator: ", "))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            }

            HStack {
                Button(T("Reset to defaults", "Standaard herstellen")) { model.resetBindings() }
                    .buttonStyle(PillButtonStyle())
                Spacer()
                Button(T("Done", "Klaar")) {
                    model.learning = nil
                    dismiss()
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 720)
        .background(Theme.panel)
    }

    private func label(_ k: ControlKind) -> String {
        switch k {
        case .knob: return T("Knob (fade)", "Knop (fade)")
        case .fader: return T("Fader (dimmer)", "Fader (dimmer)")
        case .button: return T("Button (full)", "Knop onder (vol)")
        }
    }

    private func cell(_ id: ControlID) -> some View {
        let learning = model.learning == id
        return Button {
            model.learning = learning ? nil : id
        } label: {
            Text(learning ? T("Move it…", "Beweeg…") : (model.bindings[id]?.label ?? "—"))
                .font(.system(size: 12).monospacedDigit())
                .frame(width: 120, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(learning ? Theme.accent : Theme.field))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.12)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
