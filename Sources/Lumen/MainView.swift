import SwiftUI

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmEdit = false
    @State private var confirmVenueEdit = false
    @State private var showVenueEditor = false
    @State private var showMIDI = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 0) {
                VStack(spacing: 16) {
                    if let w = model.colourWarning, model.editMode {
                        ColourWarningBanner(warning: w)
                    }
                    Spacer(minLength: 0)
                    ControllerView()
                    Spacer(minLength: 0)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if model.editMode {
                    Rectangle().fill(Theme.line).frame(width: 1)
                    ColumnEditor()
                        .frame(width: 420)
                        .background(Theme.bar)
                }
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            bottomBar
        }
        .background(Theme.window)
        .alert(T("Switch to Edit mode?", "Naar Bewerken gaan?"), isPresented: $confirmEdit) {
            Button(T("Edit", "Bewerken")) { model.editMode = true }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        } message: {
            Text(T("Every change is live on the lights immediately.", "Elke wijziging is meteen zichtbaar op de lampen."))
        }
        .alert(T("Edit venue?", "Zaal bewerken?"), isPresented: $confirmVenueEdit) {
            Button(T("Edit", "Bewerken")) { showVenueEditor = true }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        } message: {
            Text(T("Changes affect every show that uses this venue.", "Wijzigingen gelden voor elke show in deze zaal."))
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
        .sheet(isPresented: $showVenueEditor) { VenueEditor() }
        .sheet(isPresented: $showMIDI) { MIDISettings() }
    }

    private var showName: String {
        model.showURL?.deletingPathExtension().lastPathComponent ?? ""
    }

    private var topBar: some View {
        ZStack {
            HStack(spacing: 12) {
                Color.clear.frame(width: 64, height: 1)   // room for the window buttons
                Text(showName + " — " + (model.venue?.name ?? ""))
                    .font(.system(size: 13)).foregroundStyle(Theme.muted).lineLimit(1)
                Spacer()
                StatusDot(on: model.dmxConnected, label: "DMX")
                StatusDot(on: model.gridConnected, label: model.gridConnected ? "PBF4" : T("PBF4 not connected", "PBF4 niet verbonden"))
                Button {
                    showMIDI = true
                } label: { Image(systemName: "slider.vertical.3") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.muted)
                    .help(T("MIDI settings", "MIDI-instellingen"))
                Button(T("Close show", "Show sluiten")) { model.closeShow() }
                    .buttonStyle(PillButtonStyle())
            }
            HStack(spacing: 2) {
                modeButton(T("Show", "Show"), selected: !model.editMode) {
                    model.editMode = false
                    ColourPanelHelper.shared.close()
                }
                modeButton(T("Edit", "Bewerken"), selected: model.editMode) {
                    if !model.editMode { confirmEdit = true }
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.field))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.1)))
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .background(Theme.bar)
    }

    private func modeButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .frame(width: 96, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Theme.accent : Color.clear))
                .foregroundStyle(selected ? Color.white : Theme.muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var bottomBar: some View {
        HStack(spacing: 16) {
            if let v = model.venue {
                Text(T("Venue ", "Zaal ") + v.name + " · " + T("\(v.fixtures.count) fixtures", "\(v.fixtures.count) toestellen"))
                    .font(.system(size: 13)).foregroundStyle(Theme.text)
                let problems = v.patchProblems
                if !problems.isEmpty {
                    Label(T("\(problems.count) patch problem(s)", "\(problems.count) patchprobleem/-problemen"), systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12)).foregroundStyle(Theme.orange)
                        .help(problems.joined(separator: "\n"))
                }
            }
            if model.editMode {
                Button(T("Edit venue…", "Zaal bewerken…")) { confirmVenueEdit = true }
                    .buttonStyle(PillButtonStyle())
            }
            Spacer()
            Button(model.blackout ? T("BLACKOUT ON", "BLACKOUT AAN") : "BLACKOUT") { model.toggleBlackout() }
                .buttonStyle(PillButtonStyle(danger: true))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(model.blackout ? Color.white : Color.clear, lineWidth: 2))
        }
        .padding(.horizontal, 24)
        .frame(height: 56)
        .background(Theme.bar)
    }
}

struct ColourWarningBanner: View {
    @EnvironmentObject var model: AppModel
    let warning: ColourWarning

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.orange).font(.system(size: 18))
            Text(warning.text)
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 0.85, green: 0.78, blue: 0.66))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            RoundedRectangle(cornerRadius: 6).fill(warning.suggestion.color).frame(width: 30, height: 30)
            Button(T("Use this colour", "Deze kleur gebruiken")) {
                model.setColour(warning.column, warning.suggestion)
                model.colourWarning = nil
            }
            .buttonStyle(PillButtonStyle(prominent: true))
            Button(T("Keep anyway", "Toch behouden")) { model.colourWarning = nil }
                .buttonStyle(PillButtonStyle())
        }
        .padding(14)
        .frame(maxWidth: 760)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.16, green: 0.13, blue: 0.07)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.42, green: 0.29, blue: 0.08)))
    }
}
