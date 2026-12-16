import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.show == nil {
                WelcomeView()
            } else {
                MainView()
            }
        }
        .background(Theme.window)
    }
}

struct WelcomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var showVenueEditor = false
    @State private var confirmVenueEdit = false

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    model.newShow()
                } label: {
                    Label(T("New show", "Nieuwe show"), systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(prominent: true))

                Button {
                    model.chooseShow()
                } label: {
                    Text(T("Open show…", "Show openen…")).frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())

                Spacer()

                VStack(alignment: .leading, spacing: 10) {
                    Text(T("VENUE", "ZAAL")).font(.system(size: 11)).foregroundStyle(Theme.muted)
                    Picker("", selection: Binding(
                        get: { model.venue?.id ?? UUID() },
                        set: { model.selectVenue($0) }
                    )) {
                        ForEach(model.venues) { v in Text(v.name).tag(v.id) }
                    }
                    .labelsHidden()
                    if let v = model.venue {
                        Text(T("\(v.fixtures.count) fixtures", "\(v.fixtures.count) toestellen"))
                            .font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                    HStack(spacing: 10) {
                        StatusDot(on: model.dmxConnected, label: "DMX")
                        StatusDot(on: model.gridConnected, label: "PBF4")
                    }
                    Button {
                        confirmVenueEdit = true
                    } label: {
                        Text(T("Edit venue…", "Zaal bewerken…")).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))

                Picker(T("Language", "Taal"), selection: $model.language) {
                    ForEach(Language.allCases) { l in Text(l.label).tag(l) }
                }
                .pickerStyle(.menu)
                .font(.system(size: 12))
            }
            .padding(.horizontal, 20)
            .padding(.top, 44)
            .padding(.bottom, 20)
            .frame(width: 240)
            .background(Color(red: 0.07, green: 0.07, blue: 0.07))

            Rectangle().fill(Theme.line).frame(width: 1)

            // Main
            VStack(alignment: .leading, spacing: 28) {
                Text(T("Welcome to Lumen", "Welkom bij Lumen"))
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(Color(red: 0.84, green: 0.87, blue: 0.89))
                    .padding(.top, 40)

                Text(T("Recent shows", "Recente shows") + " (\(model.recents.count))")
                    .font(.system(size: 16, weight: .semibold))

                if model.recents.isEmpty {
                    Text(T("No shows yet. Make one with “New show”.", "Nog geen shows. Maak er een met “Nieuwe show”."))
                        .foregroundStyle(Theme.muted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 14)], alignment: .leading, spacing: 14) {
                        ForEach(model.recents, id: \.self) { url in
                            Button { model.openShow(url) } label: { ShowCard(url: url) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                Spacer()
                HStack {
                    Text(T("Shows save automatically.", "Shows worden automatisch bewaard."))
                        .font(.system(size: 12)).foregroundStyle(Theme.muted)
                    Spacer()
                    Toggle(T("Open the last show at startup", "Laatste show openen bij opstarten"), isOn: $model.openLastAtStartup)
                        .font(.system(size: 12))
                }
            }
            .padding(.horizontal, 48)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

struct ShowCard: View {
    let url: URL
    var body: some View {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        VStack(alignment: .leading, spacing: 6) {
            Text(url.deletingPathExtension().lastPathComponent)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
            Text(url.deletingLastPathComponent().path)
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
                .lineLimit(1).truncationMode(.middle)
            if let date {
                Text(T("Last modified ", "Laatst gewijzigd ") + date.formatted(date: .numeric, time: .shortened))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
        .contentShape(Rectangle())
    }
}
