import SwiftUI

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmLeaveShow: Page?
    @State private var showMIDI = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar(requestPage: requestPage, showMIDI: $showMIDI)
            Rectangle().fill(Theme.line).frame(height: 1)
            switch model.page {
            case .show: ShowPage()
            case .lights: LightsPage()
            case .audio: AudioPage()
            }
        }
        .background(Theme.window)
        .alert(T("Leave the Show page?", "Show-pagina verlaten?"),
               isPresented: Binding(get: { confirmLeaveShow != nil }, set: { if !$0 { confirmLeaveShow = nil } })) {
            Button(T("Continue", "Verder")) {
                if let p = confirmLeaveShow { model.page = p }
                confirmLeaveShow = nil
            }
            Button(T("Cancel", "Annuleren"), role: .cancel) { confirmLeaveShow = nil }
        } message: {
            Text(T("On Lights and Audio every change is live immediately.",
                   "Op Lampen en Audio is elke wijziging meteen live."))
        }
        .alert(T("Different venue", "Andere zaal"),
               isPresented: Binding(get: { model.venueMismatch != nil }, set: { if !$0 { model.venueMismatch = nil } })) {
            if let name = model.venueMismatch, let v = model.venues.first(where: { $0.name == name }) {
                Button(T("Switch to \(name)", "Overschakelen naar \(name)")) { model.selectVenue(v.id) }
            }
            Button(T("Continue with \(model.venue?.name ?? "")", "Verder met \(model.venue?.name ?? "")"), role: .cancel) {
                if let v = model.venue { model.selectVenue(v.id) }
            }
        } message: {
            Text(T("This show was made for \(model.venueMismatch ?? ""), but \(model.venue?.name ?? "") is selected.",
                   "Deze show is gemaakt voor \(model.venueMismatch ?? ""), maar \(model.venue?.name ?? "") is gekozen."))
        }
        .alert(model.message ?? "", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) { model.message = nil }
        }
        .sheet(isPresented: $showMIDI) { MIDISettings() }
    }

    private func requestPage(_ p: Page) {
        if model.page == .show && p != .show { confirmLeaveShow = p } else { model.page = p }
    }
}

// MARK: - Top bar: Show (left) · title (centre) · Lights / Audio + status (right)

struct TopBar: View {
    @EnvironmentObject var model: AppModel
    let requestPage: (Page) -> Void
    @Binding var showMIDI: Bool
    @State private var renaming = false
    @State private var newName = ""

    var body: some View {
        ZStack {
            HStack(spacing: 12) {
                Color.clear.frame(width: 64, height: 1)   // room for the window buttons
                Button(T("Show", "Show")) { requestPage(.show) }
                    .buttonStyle(ShowButtonStyle(active: model.page == .show))
                Spacer()
                HStack(spacing: 2) {
                    tab(T("Lights", "Lampen"), .lights)
                    tab(T("Audio", "Audio"), .audio)
                }
                .padding(2)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.1)))
                StatusDot(on: model.dmxConnected, label: "DMX")
                    .help(model.dmxConnected
                          ? T("ENTTEC on \(model.dmxPort ?? "")", "ENTTEC op \(model.dmxPort ?? "")")
                          : T("No ENTTEC DMX USB Pro found. Lumen looks for /dev/cu.usbserial-… every 2 seconds.",
                              "Geen ENTTEC DMX USB Pro gevonden. Lumen zoekt elke 2 seconden naar /dev/cu.usbserial-…"))
                Button { showMIDI = true } label: {
                    StatusDot(on: model.gridConnected, label: "PBF4")
                }
                .buttonStyle(.plain)
                .help(T("MIDI settings", "MIDI-instellingen"))
                Menu {
                    Button(T("Rename show…", "Show hernoemen…")) { newName = model.showName; renaming = true }
                    Button(T("Export for player…", "Exporteren voor speler…")) { model.exportForPlayer() }
                    Button(T("MIDI settings…", "MIDI-instellingen…")) { showMIDI = true }
                    Divider()
                    Button(T("Close show", "Show sluiten")) { model.closeShow() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            Button { newName = model.showName; renaming = true } label: {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .frame(maxWidth: 420)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(T("Click to rename the show", "Klik om de show te hernoemen"))
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(Theme.bar)
        .alert(T("Rename show", "Show hernoemen"), isPresented: $renaming) {
            TextField(T("Name", "Naam"), text: $newName)
            Button(T("Rename", "Hernoemen")) { model.renameShow(to: newName) }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        } message: {
            Text(T("The show file in Finder gets the same name.", "Het showbestand in de Finder krijgt dezelfde naam."))
        }
    }

    private var title: String {
        return model.showName + " — " + (model.venue?.name ?? "")
    }

    private func tab(_ title: String, _ p: Page) -> some View {
        let on = model.page == p
        return Button { requestPage(p) } label: {
            Text(title)
                .font(.system(size: 13, weight: on ? .semibold : .regular))
                .padding(.horizontal, 16)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Theme.accent : Color.clear))
                .foregroundStyle(on ? Color.white : Theme.muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ShowButtonStyle: ButtonStyle {
    let active: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 18)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(active ? Theme.accent : Theme.field))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.accent : Color.white.opacity(0.14)))
            .foregroundStyle(Color.white)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct BlackoutButton: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Button(model.blackout ? T("BLACKOUT ON", "BLACKOUT AAN") : "BLACKOUT") { model.toggleBlackout() }
            .buttonStyle(PillButtonStyle(danger: true))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(model.blackout ? Color.white : Color.clear, lineWidth: 2))
    }
}

// MARK: - Show page: controller + audio

struct ShowPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                FittedController()
                    .padding(20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(Theme.line).frame(width: 1)
                AudioShowPanel()
                    .frame(width: 420)
                    .background(Theme.bar)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                BlackoutButton()
                Spacer()
            }
            .padding(.horizontal, 24)
            .frame(height: 56)
            .background(Theme.bar)
        }
    }
}

// MARK: - Lights page: controller + DMX map

struct LightsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmVenueEdit = false
    @State private var showVenueEditor = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 12) {
                    if let w = model.colourWarning {
                        ColourWarningBanner(warning: w)
                    }
                    FittedController()
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Clicking the empty black area around the controller deselects the column.
                .background(
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { model.selectedColumn = nil }
                )
                Rectangle().fill(Theme.line).frame(width: 1)
                DMXMapPanel()
                    .frame(width: 420)
                    .background(Theme.bar)
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 16) {
                if let v = model.venue {
                    Text(T("Venue ", "Zaal ") + v.name + " · " + T("\(v.fixtures.count) lights", "\(v.fixtures.count) lampen"))
                        .font(.system(size: 13)).foregroundStyle(Theme.text)
                    let problems = v.patchProblems
                    if !problems.isEmpty {
                        Label(T("\(problems.count) patch problem(s)", "\(problems.count) patchprobleem/-problemen"),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12)).foregroundStyle(Theme.orange)
                            .help(problems.joined(separator: "\n"))
                    }
                }
                Button(T("Edit venue…", "Zaal bewerken…")) { confirmVenueEdit = true }
                    .buttonStyle(PillButtonStyle())
                Spacer()
                Text(T("Knobs", "Knoppen")).font(.system(size: 13)).foregroundStyle(Theme.muted)
                Picker("", selection: Binding(get: { model.show?.knobMode ?? .fade }, set: { model.setKnobMode($0) })) {
                    Text(T("Fade time", "Fadetijd")).tag(KnobMode.fade)
                    Text(T("Colour", "Kleur")).tag(KnobMode.colour)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                .help(T("Colour: for a static show. Each knob picks one of 12 colours and everything changes instantly.",
                        "Kleur: voor een statische show. Elke knop kiest een van 12 kleuren en alles verandert meteen."))
                Spacer()
                BlackoutButton()
            }
            .padding(.horizontal, 24)
            .frame(height: 56)
            .background(Theme.bar)
        }
        .alert(T("Edit venue?", "Zaal bewerken?"), isPresented: $confirmVenueEdit) {
            Button(T("Edit", "Bewerken")) { showVenueEditor = true }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        } message: {
            Text(T("Changes affect every show that uses this venue.", "Wijzigingen gelden voor elke show in deze zaal."))
        }
        .sheet(isPresented: $showVenueEditor) { VenueEditor() }
    }
}

struct ColourWarningBanner: View {
    @EnvironmentObject var model: AppModel
    let warning: ColourWarning

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.orange).font(.system(size: 16))
            Text(warning.text)
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.85, green: 0.78, blue: 0.66))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            RoundedRectangle(cornerRadius: 6).fill(warning.suggestion.color).frame(width: 26, height: 26)
            Button(T("Use this colour", "Deze kleur gebruiken")) {
                model.setColour(warning.column, warning.suggestion)
                model.colourWarning = nil
            }
            .buttonStyle(PillButtonStyle(prominent: true))
            Button(T("Keep", "Behouden")) { model.colourWarning = nil }
                .buttonStyle(PillButtonStyle())
        }
        .padding(12)
        .frame(maxWidth: 640)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.16, green: 0.13, blue: 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.42, green: 0.29, blue: 0.08)))
    }
}
