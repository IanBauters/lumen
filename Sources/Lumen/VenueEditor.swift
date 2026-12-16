import SwiftUI

/// Edit the venue: fixtures, groups, profiles and DMX addresses. Works on a copy until "Done".
struct VenueEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var draft = Venue(name: "")
    @State private var loaded = false

    // "Add fixtures" row
    @State private var addCount = 1
    @State private var addProfile = "drgbw5"
    @State private var addGroup = ""
    @State private var addName = "Slimpar"

    @State private var newVenueName = ""
    @State private var askNewVenue = false
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(T("Venue", "Zaal")).font(.system(size: 20, weight: .light))
                TextField(T("Name", "Naam"), text: $draft.name)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                Spacer()
                Button(T("New venue…", "Nieuwe zaal…")) { newVenueName = ""; askNewVenue = true }
                    .buttonStyle(PillButtonStyle())
                Button(T("Delete venue", "Zaal verwijderen")) { confirmDelete = true }
                    .buttonStyle(PillButtonStyle())
                    .disabled(model.venues.count < 2)
            }

            let problems = draft.patchProblems
            if problems.isEmpty {
                Label(T("No address conflicts", "Geen adresconflicten"), systemImage: "checkmark")
                    .font(.system(size: 12)).foregroundStyle(Theme.green)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(problems, id: \.self) { p in
                        Label(p, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12)).foregroundStyle(Theme.orange)
                    }
                }
            }

            // Header
            HStack(spacing: 8) {
                Text("#").frame(width: 50, alignment: .leading)
                Text(T("Name", "Naam")).frame(width: 150, alignment: .leading)
                Text(T("Group", "Groep")).frame(width: 130, alignment: .leading)
                Text(T("Type / DMX mode", "Type / DMX-modus")).frame(width: 250, alignment: .leading)
                Text(T("Address", "Adres")).frame(width: 70, alignment: .leading)
                Text(T("Channels", "Kanalen")).frame(width: 80, alignment: .leading)
                Spacer()
            }
            .font(.system(size: 11)).foregroundStyle(Theme.muted)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(draft.fixtures) { item in
                        row(binding(item.id))
                    }
                }
            }
            .frame(minHeight: 260)

            // Add row
            HStack(spacing: 8) {
                Text(T("Add", "Toevoegen")).font(.system(size: 13, weight: .semibold))
                Stepper(value: $addCount, in: 1...64) { Text("\(addCount) ×") }
                    .frame(width: 90)
                TextField(T("Name", "Naam"), text: $addName).textFieldStyle(.roundedBorder).frame(width: 130)
                TextField(T("Group (e.g. Front truss)", "Groep (bv. Voortruss)"), text: $addGroup)
                    .textFieldStyle(.roundedBorder).frame(width: 170)
                Picker("", selection: $addProfile) {
                    ForEach(Profile.all) { p in Text(p.name).tag(p.id) }
                }
                .labelsHidden().frame(width: 250)
                Button(T("Add", "Toevoegen")) { addFixtures() }
                    .buttonStyle(PillButtonStyle(prominent: true))
            }
            Text(T("New fixtures get the next free numbers and addresses. Change them afterwards to match how the lights are set.",
                   "Nieuwe toestellen krijgen de volgende vrije nummers en adressen. Pas ze daarna aan zoals de lampen ingesteld staan."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
            Text(T("The fixture types are generic for now. Pick the mode that matches the lights' channel order; exact profiles follow once the models are known.",
                   "De types zijn voorlopig algemeen. Kies de modus die past bij de kanaalvolgorde van de lampen; exacte profielen volgen zodra de modellen gekend zijn."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)

            HStack {
                Spacer()
                Button(T("Cancel", "Annuleren")) { dismiss() }
                    .buttonStyle(PillButtonStyle())
                Button(T("Done", "Klaar")) {
                    draft.fixtures.sort { $0.number < $1.number }
                    model.updateVenue(draft)
                    dismiss()
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 960, height: 640)
        .background(Theme.panel)
        .onAppear {
            if !loaded, let v = model.venue { draft = v; loaded = true }
        }
        .alert(T("New venue", "Nieuwe zaal"), isPresented: $askNewVenue) {
            TextField(T("Name", "Naam"), text: $newVenueName)
            Button(T("Create", "Aanmaken")) {
                model.updateVenue(draft)
                model.addVenue(named: newVenueName.isEmpty ? T("New venue", "Nieuwe zaal") : newVenueName)
                model.selectVenue(model.venue!.id)
                if let v = model.venue { draft = v }
            }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        }
        .alert(T("Delete \(draft.name)?", "\(draft.name) verwijderen?"), isPresented: $confirmDelete) {
            Button(T("Delete", "Verwijderen"), role: .destructive) {
                model.deleteVenue(draft.id)
                if let v = model.venue { model.selectVenue(v.id) }
                dismiss()
            }
            Button(T("Cancel", "Annuleren"), role: .cancel) {}
        } message: {
            Text(T("Shows made for this venue keep working once you pick another venue.",
                   "Shows voor deze zaal blijven werken als je een andere zaal kiest."))
        }
    }

    private func binding(_ id: UUID) -> Binding<Fixture> {
        Binding(
            get: { draft.fixtures.first { $0.id == id } ?? Fixture(number: 0, name: "", group: "", profileID: "dim1", address: 1) },
            set: { new in
                if let i = draft.fixtures.firstIndex(where: { $0.id == id }) { draft.fixtures[i] = new }
            }
        )
    }

    private func row(_ f: Binding<Fixture>) -> some View {
        let id = f.wrappedValue.id
        return HStack(spacing: 8) {
            TextField("", value: f.number, format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 50)
            TextField("", text: f.name)
                .textFieldStyle(.roundedBorder).frame(width: 150)
            TextField("", text: f.group)
                .textFieldStyle(.roundedBorder).frame(width: 130)
            Picker("", selection: f.profileID) {
                ForEach(Profile.all) { p in Text(p.name).tag(p.id) }
            }
            .labelsHidden().frame(width: 250)
            TextField("", value: f.address, format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 70)
            Text("\(f.wrappedValue.address)–\(f.wrappedValue.lastAddress)")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .frame(width: 80, alignment: .leading)
            Button {
                DispatchQueue.main.async { draft.fixtures.removeAll { $0.id == id } }
            } label: { Image(systemName: "trash") }
                .buttonStyle(.plain).foregroundStyle(Theme.muted)
                .help(T("Remove", "Verwijderen"))
            Spacer()
        }
    }

    private func addFixtures() {
        let profile = Profile.find(addProfile)
        var number = (draft.fixtures.map { $0.number }.max() ?? 0) + 1
        var address = (draft.fixtures.map { $0.lastAddress }.max() ?? 0) + 1
        for _ in 0..<addCount {
            let name = addName.isEmpty ? "\(number)" : "\(addName) \(number)"
            draft.fixtures.append(Fixture(number: number, name: name, group: addGroup, profileID: profile.id, address: address))
            number += 1
            address += profile.footprint
        }
    }
}
