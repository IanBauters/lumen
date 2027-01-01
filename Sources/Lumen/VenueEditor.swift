import SwiftUI

/// Edit the venue: bars, fixtures in cable order, profiles and DMX addresses. Works on a copy until "Done".
struct VenueEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var draft = Venue(name: "")
    @State private var loaded = false

    // "Add fixtures" row
    @State private var addCount = 1
    @State private var addProfile = "bt50ww-2f"
    @State private var addRow = ""
    @State private var newRowName = ""
    @State private var addName = "BT-Theatre 50WW"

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

            HStack(alignment: .top, spacing: 20) {
                rowsPanel.frame(width: 260)
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("Lights in cable order — the first one is plugged into the ENTTEC",
                           "Lampen in kabelvolgorde — de eerste hangt aan de ENTTEC"))
                        .font(.system(size: 12, weight: .semibold))
                    HStack(spacing: 8) {
                        Text("#").frame(width: 50, alignment: .leading)
                        Text(T("Name", "Naam")).frame(width: 130, alignment: .leading)
                        Text(T("Bar", "Balk")).frame(width: 120, alignment: .leading)
                        Text(T("Type / DMX mode", "Type / DMX-modus")).frame(width: 190, alignment: .leading)
                        Text(T("Address", "Adres")).frame(width: 60, alignment: .leading)
                        Text(T("Channels", "Kanalen")).frame(width: 70, alignment: .leading)
                        Text(T("Smoothness", "Vloeiendheid")).frame(width: 150, alignment: .leading)
                        Spacer()
                    }
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(Array(draft.fixtures.enumerated()), id: \.element.id) { i, item in
                                row(binding(item.id), index: i)
                            }
                        }
                    }
                }
            }
            .frame(minHeight: 280)

            // Add row
            HStack(spacing: 8) {
                Text(T("Add", "Toevoegen")).font(.system(size: 13, weight: .semibold))
                Stepper(value: $addCount, in: 1...64) { Text("\(addCount) ×") }
                    .frame(width: 90)
                TextField(T("Name", "Naam"), text: $addName).textFieldStyle(.roundedBorder).frame(width: 130)
                Text(T("on", "op")).font(.system(size: 13)).foregroundStyle(Theme.muted)
                Picker("", selection: $addRow) {
                    ForEach(draft.rows, id: \.self) { r in Text(r).tag(r) }
                }
                .labelsHidden().frame(width: 150)
                .disabled(draft.rows.isEmpty)
                Picker("", selection: Binding(get: { addProfile }, set: { new in
                    addProfile = new
                    if let lamp = Profile.find(new).lampName { addName = lamp }
                })) {
                    Section(T("Known lamps", "Gekende lampen")) {
                    ForEach(Profile.known) { p in Text(p.name).tag(p.id) }
                }
                Section(T("Generic", "Algemeen")) {
                    ForEach(Profile.generic) { p in Text(p.name).tag(p.id) }
                }
                }
                .labelsHidden().frame(width: 250)
                Button(T("Add", "Toevoegen")) { addFixtures() }
                    .buttonStyle(PillButtonStyle(prominent: true))
                    .disabled(draft.rows.isEmpty)
            }
            Text(T("New fixtures get the next free numbers and addresses. Change them afterwards to match how the lights are set.",
                   "Nieuwe toestellen krijgen de volgende vrije nummers en adressen. Pas ze daarna aan zoals de lampen ingesteld staan."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
            Text(T("Pick the lamp and the channel mode it is set to on its own menu (for the BT-Theatre 50WW: CHANNEL MODE). For other lamps, pick the generic type with the same channel order.",
                   "Kies de lamp en de kanaalmodus die op de lamp zelf ingesteld staat (bij de BT-Theatre 50WW: CHANNEL MODE). Voor andere lampen kies je het algemene type met dezelfde kanaalvolgorde."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)

            HStack {
                Spacer()
                Button(T("Cancel", "Annuleren")) { dismiss() }
                    .buttonStyle(PillButtonStyle())
                Button(T("Done", "Klaar")) {
                    draft.normaliseRows()
                    model.updateVenue(draft)
                    dismiss()
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 1220, height: 680)
        .background(Theme.panel)
        .onAppear {
            if !loaded, let v = model.venue { draft = v; loaded = true }
            if draft.rows.isEmpty { draft.rows = [T("Bar 1", "Balk 1")] }
            addRow = draft.rows.first ?? ""
        }
        .alert(T("New venue", "Nieuwe zaal"), isPresented: $askNewVenue) {
            TextField(T("Name", "Naam"), text: $newVenueName)
            Button(T("Create", "Aanmaken")) {
                model.updateVenue(draft)
                model.addVenue(named: newVenueName.isEmpty ? T("New venue", "Nieuwe zaal") : newVenueName)
                model.selectVenue(model.venue!.id)
                if let v = model.venue { draft = v }
                if draft.rows.isEmpty { draft.rows = [T("Bar 1", "Balk 1")] }
                addRow = draft.rows.first ?? ""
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
            get: { draft.fixtures.first { $0.id == id } ?? Fixture(number: 0, name: "", row: "", profileID: "dim1", address: 1) },
            set: { new in
                if let i = draft.fixtures.firstIndex(where: { $0.id == id }) { draft.fixtures[i] = new }
            }
        )
    }

    private func row(_ f: Binding<Fixture>, index: Int) -> some View {
        let id = f.wrappedValue.id
        return HStack(spacing: 8) {
            TextField("", value: f.number, format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 50)
            TextField("", text: f.name)
                .textFieldStyle(.roundedBorder).frame(width: 130)
            Picker("", selection: f.row) {
                ForEach(draft.rows, id: \.self) { r in Text(r).tag(r) }
            }
            .labelsHidden().frame(width: 120)
            Picker("", selection: f.profileID) {
                Section(T("Known lamps", "Gekende lampen")) {
                    ForEach(Profile.known) { p in Text(p.name).tag(p.id) }
                }
                Section(T("Generic", "Algemeen")) {
                    ForEach(Profile.generic) { p in Text(p.name).tag(p.id) }
                }
            }
            .labelsHidden().frame(width: 190)
            TextField("", value: f.address, format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 60)
            Text("\(f.wrappedValue.address)–\(f.wrappedValue.lastAddress)")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .frame(width: 70, alignment: .leading)
            smoothness(f)
                .frame(width: 150, alignment: .leading)
            HStack(spacing: 8) {
                Button { moveFixture(id, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0)
                    .help(T("Earlier on the cable", "Eerder op de kabel"))
                Button { moveFixture(id, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == draft.fixtures.count - 1)
                    .help(T("Later on the cable", "Later op de kabel"))
                Button {
                    DispatchQueue.main.async { draft.fixtures.removeAll { $0.id == id } }
                } label: { Image(systemName: "trash") }
                    .help(T("Remove", "Verwijderen"))
            }
            .buttonStyle(.plain).foregroundStyle(Theme.muted)
            Spacer()
        }
    }

    /// 16-bit status of a light, with a hint when the lamp itself can do better.
    @ViewBuilder
    private func smoothness(_ f: Binding<Fixture>) -> some View {
        let p = f.wrappedValue.profile
        if p.isSixteenBit {
            Label("16-bit", systemImage: "checkmark.circle.fill")
                .font(.system(size: 12)).foregroundStyle(Theme.green)
                .help(T("Smooth fades: this mode has fine channels.", "Vloeiende fades: deze modus heeft fijne kanalen."))
        } else if let better = p.sixteenBitMode {
            Button {
                f.wrappedValue.profileID = better
            } label: {
                Label(T("Can do 16-bit", "Kan 16-bit"), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12)).foregroundStyle(Theme.orange)
            }
            .buttonStyle(.plain)
            .help(T("This lamp can do 16-bit. Set it to \(Profile.find(better).name.components(separatedBy: " · ").last ?? "") in the lamp's own menu, then click here to switch Lumen too. Check the addresses after that.",
                    "Deze lamp kan 16-bit. Zet ze op \(Profile.find(better).name.components(separatedBy: " · ").last ?? "") in het menu van de lamp zelf en klik dan hier om Lumen mee te zetten. Controleer daarna de adressen."))
        } else if p.canSplitLevel {
            Toggle(T("Finer steps", "Fijnere stappen"), isOn: f.fineSteps)
                .toggleStyle(.checkbox)
                .font(.system(size: 12))
                .help(T("8-bit lamp: Lumen splits the level over the dimmer and the colour channels for finer steps near black. Switch off only if this lamp reacts strangely.",
                        "8-bit lamp: Lumen verdeelt het niveau over de dimmer en de kleurkanalen voor fijnere stappen vlak bij zwart. Enkel uitzetten als deze lamp er vreemd op reageert."))
        } else {
            Text("8-bit").font(.system(size: 12)).foregroundStyle(Theme.muted)
                .help(T("This lamp has no 16-bit mode.", "Deze lamp heeft geen 16-bit-modus."))
        }
    }

    private func moveFixture(_ id: UUID, by offset: Int) {
        guard let i = draft.fixtures.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard j >= 0, j < draft.fixtures.count else { return }
        draft.fixtures.swapAt(i, j)
    }

    // MARK: Bars

    private var rowsPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(T("Bars, nearest to the computer first", "Balken, dichtst bij de computer eerst"))
                .font(.system(size: 12, weight: .semibold))
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(draft.rows.enumerated()), id: \.offset) { i, name in
                        HStack(spacing: 6) {
                            TextField("", text: Binding(get: { name }, set: { renameRow(at: i, to: $0) }))
                                .textFieldStyle(.roundedBorder)
                            Button { toggleDirection(name) } label: {
                                Image(systemName: draft.reversedRows.contains(name) ? "arrow.left" : "arrow.right")
                            }
                            .help(T("Direction the cable runs on this bar, seen from the computer",
                                    "Richting van de kabel op deze balk, gezien vanaf de computer"))
                            Button { reverseLights(on: name) } label: { Image(systemName: "arrow.left.arrow.right") }
                                .disabled(draft.fixtures.filter { $0.row == name }.count < 2)
                                .help(T("Reverse the cable order of the lights on this bar", "Draai de kabelvolgorde van de lampen op deze balk om"))
                            Button { moveRow(i, by: -1) } label: { Image(systemName: "chevron.up") }.disabled(i == 0)
                            Button { moveRow(i, by: 1) } label: { Image(systemName: "chevron.down") }.disabled(i == draft.rows.count - 1)
                            Button { deleteRow(i) } label: { Image(systemName: "trash") }
                                .disabled(draft.fixtures.contains { $0.row == name } || draft.rows.count < 2)
                                .help(T("Only empty bars can be removed", "Enkel lege balken kunnen weg"))
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.muted)
                    }
                }
            }
            HStack(spacing: 6) {
                TextField(T("New bar", "Nieuwe balk"), text: $newRowName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addRowNamed)
                Button(T("Add", "Toevoegen"), action: addRowNamed)
                    .buttonStyle(PillButtonStyle())
            }
        }
    }

    private func addRowNamed() {
        var name = newRowName.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { name = T("Bar \(draft.rows.count + 1)", "Balk \(draft.rows.count + 1)") }
        guard !draft.rows.contains(name) else { return }
        draft.rows.append(name)
        addRow = name
        newRowName = ""
    }

    private func renameRow(at i: Int, to new: String) {
        guard i < draft.rows.count else { return }
        let old = draft.rows[i]
        guard !new.isEmpty, new != old, !draft.rows.contains(new) else { return }
        draft.rows[i] = new
        for k in draft.fixtures.indices where draft.fixtures[k].row == old { draft.fixtures[k].row = new }
        if let r = draft.reversedRows.firstIndex(of: old) { draft.reversedRows[r] = new }
        if addRow == old { addRow = new }
    }

    private func toggleDirection(_ name: String) {
        if let i = draft.reversedRows.firstIndex(of: name) { draft.reversedRows.remove(at: i) }
        else { draft.reversedRows.append(name) }
    }

    /// The lights of one bar keep their places in the list, but in the opposite order.
    private func reverseLights(on row: String) {
        let slots = draft.fixtures.indices.filter { draft.fixtures[$0].row == row }
        let reversed = slots.map { draft.fixtures[$0] }.reversed()
        for (slot, f) in zip(slots, reversed) { draft.fixtures[slot] = f }
    }

    private func moveRow(_ i: Int, by offset: Int) {
        let j = i + offset
        guard j >= 0, j < draft.rows.count else { return }
        draft.rows.swapAt(i, j)
    }

    private func deleteRow(_ i: Int) {
        guard i < draft.rows.count else { return }
        let name = draft.rows.remove(at: i)
        draft.reversedRows.removeAll { $0 == name }
        if addRow == name { addRow = draft.rows.first ?? "" }
    }

    private func addFixtures() {
        let profile = Profile.find(addProfile)
        let base = addName.trimmingCharacters(in: .whitespaces)
        var number = (draft.fixtures.map { $0.number }.max() ?? 0) + 1
        var address = (draft.fixtures.map { $0.lastAddress }.max() ?? 0) + 1
        // Names count per lamp name: Slimpar 1, Slimpar 2 … BT-Theatre 50WW 1, 2 …
        var count = draft.fixtures.compactMap { f -> Int? in
            guard f.name.hasPrefix(base + " ") else { return nil }
            return Int(f.name.dropFirst(base.count + 1))
        }.max() ?? 0
        for _ in 0..<addCount {
            count += 1
            let name = base.isEmpty ? "\(number)" : "\(base) \(count)"
            draft.fixtures.append(Fixture(number: number, name: name, row: addRow.isEmpty ? (draft.rows.first ?? "") : addRow, profileID: profile.id, address: address))
            number += 1
            address += profile.footprint
        }
    }
}
