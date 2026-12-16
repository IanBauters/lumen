import SwiftUI

/// Right-hand panel in Edit mode: name and fixtures of the selected column.
struct ColumnEditor: View {
    @EnvironmentObject var model: AppModel
    @State private var numbersText = ""

    private var c: Int { model.selectedColumn }
    private var column: Column? { model.show?.columns[c] }
    private var selected: [Int] { column?.fixtures ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(T("COLUMN \(c + 1)", "KOLOM \(c + 1)"))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                TextField("", text: Binding(
                    get: { column?.name ?? "" },
                    set: { model.rename(c, $0) }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12)))
            }

            if let v = model.venue {
                let total = v.fixtures.count
                HStack {
                    Text(T("FIXTURES", "TOESTELLEN")).font(.system(size: 11)).foregroundStyle(Theme.muted)
                    Spacer()
                    Text(T("\(selected.count) of \(total) selected", "\(selected.count) van \(total) gekozen"))
                        .font(.system(size: 12))
                }

                HStack(spacing: 6) {
                    chip(T("All", "Alles")) { model.setFixtures(c, v.fixtures.map { $0.number }) }
                    chip(T("None", "Geen")) { model.setFixtures(c, []) }
                }

                HStack(spacing: 8) {
                    Text(T("Numbers", "Nummers")).font(.system(size: 12)).foregroundStyle(Theme.muted)
                    TextField(T("e.g. 1-8, 12", "bv. 1-8, 12"), text: $numbersText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .onSubmit { applyNumbers(v) }
                    Button(T("Apply", "Toepassen")) { applyNumbers(v) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.13, green: 0.13, blue: 0.13)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12)))

                if v.fixtures.isEmpty {
                    Text(T("This venue has no fixtures yet. Add them with “Edit venue…” at the bottom.",
                           "Deze zaal heeft nog geen toestellen. Voeg ze toe met “Zaal bewerken…” onderaan."))
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(v.groups, id: \.self) { group in
                            groupSection(group, v)
                        }
                    }
                }

                Text(T("Dots show other columns that use a light. Last touched sets the colour, highest level wins.",
                       "Bolletjes tonen andere kolommen met dat toestel. Laatst aangeraakt bepaalt de kleur, hoogste niveau wint."))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .onAppear { numbersText = NumberRange.format(selected) }
        .onChange(of: selected) { _, new in numbersText = NumberRange.format(new) }
        .onChange(of: model.selectedColumn) { _, _ in numbersText = NumberRange.format(selected) }
    }

    private func applyNumbers(_ v: Venue) {
        let valid = Set(v.fixtures.map { $0.number })
        model.setFixtures(c, NumberRange.parse(numbersText).filter { valid.contains($0) })
        numbersText = NumberRange.format(model.show?.columns[c].fixtures ?? [])
    }

    private func chip(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12))
                .padding(.horizontal, 12).frame(height: 26)
                .background(Capsule().fill(Theme.field))
                .overlay(Capsule().stroke(Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func groupSection(_ group: String, _ v: Venue) -> some View {
        let members = v.fixtures.filter { $0.group == group }.sorted { $0.number < $1.number }
        let numbers = members.map { $0.number }
        let allOn = !numbers.isEmpty && numbers.allSatisfy { selected.contains($0) }
        let types = Array(Set(members.map { $0.profile.name })).sorted().joined(separator: ", ")
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(group.isEmpty ? T("No group", "Geen groep") : group).font(.system(size: 12, weight: .semibold))
                Text("· " + types).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1)
                Spacer()
                Button(allOn ? T("Clear", "Wissen") : T("Select all", "Alles kiezen")) {
                    if allOn {
                        model.setFixtures(c, selected.filter { !numbers.contains($0) })
                    } else {
                        model.setFixtures(c, selected + numbers)
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Theme.accent)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 4) {
                ForEach(members) { f in
                    tile(f)
                }
            }
        }
    }

    private func tile(_ f: Fixture) -> some View {
        let on = selected.contains(f.number)
        let others: [RGB] = (0..<4).compactMap { k in
            guard k != c, let col = model.show?.columns[k], col.fixtures.contains(f.number) else { return nil }
            return col.colour
        }
        return Button {
            if on { model.setFixtures(c, selected.filter { $0 != f.number }) }
            else { model.setFixtures(c, selected + [f.number]) }
        } label: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(on ? Theme.accent : Color(red: 0.14, green: 0.14, blue: 0.15))
                RoundedRectangle(cornerRadius: 6).stroke(on ? Theme.accent : Color(red: 0.22, green: 0.22, blue: 0.23))
                Text("\(f.number)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(on ? Color.white : Color(red: 0.81, green: 0.81, blue: 0.81))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(spacing: 2) {
                    ForEach(0..<others.count, id: \.self) { i in
                        Circle().fill(others[i].color).frame(width: 5, height: 5)
                    }
                }
                .padding(.bottom, 3)
            }
            .frame(height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(f.name + " · DMX \(f.address)")
    }
}
