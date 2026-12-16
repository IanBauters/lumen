import SwiftUI
import UniformTypeIdentifiers

// MARK: - Show page: now playing, current + upcoming cues, GO / STOP

struct AudioShowPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let _ = model.clock   // redraw the countdowns
        let cues = model.show?.cues ?? []
        let playing = model.activeCues
        let main = playing.last(where: { !$0.isSilence }) ?? playing.last

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(T("AUDIO", "AUDIO")).font(.system(size: 11)).foregroundStyle(Theme.muted)
                Spacer()
                Text(T("Output: ", "Uitgang: ") + outputName)
                    .font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1)
            }

            // Now playing + big countdown
            VStack(alignment: .leading, spacing: 6) {
                Text(main.map { T("NOW PLAYING · CUE \($0.number)", "NU BEZIG · CUE \($0.number)") } ?? T("NOTHING PLAYING", "NIETS BEZIG"))
                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                Text(main?.name ?? "—")
                    .font(.system(size: 19, weight: .medium)).lineLimit(1)
                Text(formatTime(main.map { model.audio.timeLeft($0.id) } ?? 0))
                    .font(.system(size: 52, weight: .ultraLight).monospacedDigit())
                    .foregroundStyle(main == nil ? Color(white: 0.35) : Color.white)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(white: 0.17))
                        Capsule().fill(Color(white: 0.85))
                            .frame(width: g.size.width * (main.map { model.audio.progress($0.id) } ?? 0))
                    }
                }
                .frame(height: 4)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.085)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(white: 0.17)))

            // Playing rows, then what's next (greyed)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(playing) { a in
                        playingRow(a)
                    }
                    ForEach(Array(cues.enumerated()), id: \.element.id) { i, cue in
                        if i >= model.nextCue {
                            upcomingRow(cue, index: i, isNext: i == model.nextCue)
                        }
                    }
                    if cues.isEmpty {
                        Text(T("No cues yet. Add music on the Audio page.", "Nog geen cues. Voeg muziek toe op de Audio-pagina."))
                            .font(.system(size: 12)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 6)
                    }
                }
            }

            HStack(spacing: 10) {
                Button { model.go() } label: {
                    HStack(spacing: 12) {
                        Text("GO").font(.system(size: 24, weight: .bold))
                        Text(T("space", "spatie"))
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.15)))
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.green))
                    .foregroundStyle(Color(red: 0.02, green: 0.15, blue: 0.06))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.nextCue >= cues.count)
                .opacity(model.nextCue >= cues.count ? 0.4 : 1)

                Button { model.stopAudio() } label: {
                    VStack(spacing: 2) {
                        Text("STOP").font(.system(size: 16, weight: .semibold))
                        Text("esc").font(.system(size: 11)).opacity(0.75)
                    }
                    .frame(width: 116, height: 62)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.16, green: 0.09, blue: 0.09)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.35, green: 0.16, blue: 0.15)))
                    .foregroundStyle(Color(red: 1, green: 0.54, blue: 0.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Text(T("Esc fades all audio out; press it again during the fade to stop at once. Click a grey cue to make it next.",
                   "Esc laat alle audio uitfaden; druk nog eens tijdens de fade om meteen te stoppen. Klik op een grijze cue om die als volgende te zetten."))
                .font(.system(size: 11)).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
    }

    private var outputName: String {
        guard let uid = model.show?.audioDevice else { return T("System default", "Systeemstandaard") }
        return AudioOutputs.list().first { $0.id == uid }?.name ?? uid
    }

    private func playingRow(_ a: ActiveCue) -> some View {
        HStack(spacing: 10) {
            Text("\(a.number)").font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.muted).frame(width: 20, alignment: .leading)
            Circle().fill(a.isSilence ? Color(white: 0.5) : Theme.green).frame(width: 7, height: 7)
            Text(a.isSilence ? T("Silence · fading out", "Stilte · fade uit") : a.name)
                .font(.system(size: 13)).lineLimit(1)
                .italic(a.isSilence)
            Spacer()
            if a.loop { Text("↻ loop").font(.system(size: 11)).foregroundStyle(Theme.muted) }
            if a.fadingOut && !a.isSilence { Text(T("fading", "fade")).font(.system(size: 11)).foregroundStyle(Theme.orange) }
            Text("−" + formatTime(model.audio.timeLeft(a.id)))
                .font(.system(size: 13).monospacedDigit())
            if !a.isSilence {
                Button { model.stopCue(a.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Color(white: 0.3)))
                }
                .buttonStyle(.plain).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.12, green: 0.16, blue: 0.13)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(red: 0.18, green: 0.29, blue: 0.21)))
    }

    private func upcomingRow(_ cue: Cue, index: Int, isNext: Bool) -> some View {
        Button { model.setNextCue(index) } label: {
            HStack(spacing: 10) {
                Text("\(index + 1)").font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.muted).frame(width: 20, alignment: .leading)
                Circle().fill(isNext ? Color(white: 0.42) : Color.clear).frame(width: 7, height: 7)
                Text(cue.kind == .silence ? T("Silence · fade out", "Stilte · fade uit") : cue.name)
                    .font(.system(size: 13)).lineLimit(1)
                    .italic(cue.kind == .silence)
                Spacer()
                if isNext { Text(T("next", "volgende")).font(.system(size: 11)).foregroundStyle(Theme.muted) }
                if cue.loop { Text("↻").font(.system(size: 11)).foregroundStyle(Theme.muted) }
                Text(cue.kind == .silence ? String(format: "%.0f s", cue.duration) : formatTime(cue.duration))
                    .font(.system(size: 13).monospacedDigit())
            }
            .foregroundStyle(Color(white: 0.64))
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 8).fill(isNext ? Color(white: 0.115) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(isNext ? Color(white: 0.2) : Color.clear))
            .opacity(isNext ? 0.8 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Audio page: the cue list editor

struct AudioPage: View {
    @EnvironmentObject var model: AppModel
    @State private var dropTarget = false

    var body: some View {
        let cues = model.show?.cues ?? []
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("Cue list", "Cuelijst")).font(.system(size: 26, weight: .light))
                    Text(T("Program the music here. Play it from the Show page with Space (GO) and Esc (STOP).",
                           "Programmeer hier de muziek. Speel ze af vanaf de Show-pagina met spatie (GO) en Esc (STOP)."))
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button(T("+ Silence", "+ Stilte")) { model.addSilence() }
                    .buttonStyle(PillButtonStyle())
                Button(T("Add files…", "Bestanden toevoegen…")) { model.addAudioFiles() }
                    .buttonStyle(PillButtonStyle(prominent: true))
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            Rectangle().fill(Theme.line).frame(height: 1)

            HStack(spacing: 10) {
                Text(T("CUE", "CUE")).frame(width: 36, alignment: .leading)
                Color.clear.frame(width: 24, height: 1)
                Text(T("NAME", "NAAM")).frame(maxWidth: .infinity, alignment: .leading)
                Text(T("FILE", "BESTAND")).frame(width: 220, alignment: .leading)
                Text(T("LENGTH", "DUUR")).frame(width: 70, alignment: .leading)
                Text(T("LOOP", "HERHALEN")).frame(width: 70, alignment: .leading)
                Text(T("STOP ON NEXT GO", "STOP BIJ VOLGENDE GO")).frame(width: 130, alignment: .leading)
                Color.clear.frame(width: 84, height: 1)
            }
            .font(.system(size: 10)).foregroundStyle(Theme.muted)
            .padding(.horizontal, 42)
            .padding(.top, 14)
            .padding(.bottom, 6)

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(cues.enumerated()), id: \.element.id) { i, cue in
                        CueRow(cue: cue, index: i, isNext: i == model.nextCue,
                               isPlaying: model.activeCues.contains { $0.cueID == cue.id })
                    }
                    Text(T("Drop audio files here. They are copied into the show, so it can be backed up or moved in one piece.",
                           "Sleep audiobestanden hierheen. Ze worden in de show gekopieerd, zodat je ze in één geheel kan bewaren of verplaatsen."))
                        .font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                            .foregroundStyle(dropTarget ? Theme.accent : Color(white: 0.24)))
                        .padding(.top, 6)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 20)
            }
            .onDrop(of: [.fileURL], isTargeted: $dropTarget) { providers in
                loadDropped(providers)
                return true
            }

            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 14) {
                Text(T("Output", "Uitgang")).font(.system(size: 13)).foregroundStyle(Theme.muted)
                Picker("", selection: Binding(
                    get: { model.show?.audioDevice ?? "" },
                    set: { model.show?.audioDevice = $0.isEmpty ? nil : $0 }
                )) {
                    Text(T("System default", "Systeemstandaard")).tag("")
                    ForEach(AudioOutputs.list()) { d in Text(d.name).tag(d.id) }
                }
                .labelsHidden()
                .frame(width: 240)
                Spacer()
                Text(T("Stop fade (Esc)", "Stopfade (Esc)")).font(.system(size: 13)).foregroundStyle(Theme.muted)
                Stepper(value: Binding(get: { model.show?.stopFade ?? 1 }, set: { model.show?.stopFade = $0 }),
                        in: 0...10, step: 0.5) {
                    Text(String(format: "%.1f s", model.show?.stopFade ?? 1)).font(.system(size: 13).monospacedDigit())
                }
                .fixedSize()
            }
            .padding(.horizontal, 24)
            .frame(height: 56)
            .background(Theme.bar)
        }
    }

    private func loadDropped(_ providers: [NSItemProvider]) {
        var urls: [URL] = []
        let group = DispatchGroup()
        for p in providers {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async {
                    if let url { urls.append(url) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            let audio = urls.filter { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audio) ?? false }
            model.addAudioFiles(audio)
        }
    }
}

struct CueRow: View {
    @EnvironmentObject var model: AppModel
    let cue: Cue
    let index: Int
    let isNext: Bool
    let isPlaying: Bool

    var body: some View {
        let silence = cue.kind == .silence
        let previewing = model.previewCueID == cue.id
        HStack(spacing: 10) {
            Text("\(index + 1)").font(.system(size: 14).monospacedDigit()).foregroundStyle(Theme.muted)
                .frame(width: 36, alignment: .leading)
            Group {
                if silence {
                    Color.clear
                } else {
                    Button { model.togglePreview(cue) } label: {
                        Image(systemName: previewing ? "stop.fill" : "play.fill")
                            .font(.system(size: 10))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(previewing ? Theme.accent : Theme.field))
                            .overlay(Circle().stroke(Color.white.opacity(previewing ? 0 : 0.14)))
                            .foregroundStyle(Color.white)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(previewing ? T("Stop listening", "Stop beluisteren")
                                     : T("Listen to this file (does not start the show)", "Beluister dit bestand (start de show niet)"))
                }
            }
            .frame(width: 24)
            TextField("", text: Binding(get: { cue.name }, set: { var c = cue; c.name = $0; model.updateCue(c) }))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .italic(silence)
                .foregroundStyle(silence ? Theme.muted : Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if previewing {
                    PreviewScrubber()
                } else {
                    Text(silence ? T("Fades out what is playing, then ends", "Fadet uit wat speelt, stopt dan") : cue.fileName)
                        .font(.system(size: 12)).foregroundStyle(Theme.muted).lineLimit(1)
                        .help(cue.fileName)
                }
            }
            .frame(width: 220, alignment: .leading)
            Group {
                if silence {
                    HStack(spacing: 2) {
                        TextField("", value: Binding(get: { cue.duration }, set: { var c = cue; c.duration = max(0.5, min(60, $0)); model.updateCue(c) }),
                                  format: .number.precision(.fractionLength(0...1)))
                            .textFieldStyle(.roundedBorder).frame(width: 46)
                        Text("s").font(.system(size: 12)).foregroundStyle(Theme.muted)
                    }
                } else {
                    Text(formatTime(cue.duration)).font(.system(size: 14).monospacedDigit())
                }
            }
            .frame(width: 70, alignment: .leading)
            Group {
                if silence { Text("—").foregroundStyle(Theme.muted) } else {
                    Toggle("", isOn: Binding(get: { cue.loop }, set: { var c = cue; c.loop = $0; model.updateCue(c) }))
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                }
            }
            .frame(width: 70, alignment: .leading)
            Group {
                if silence { Text("—").foregroundStyle(Theme.muted) } else {
                    Toggle("", isOn: Binding(get: { cue.stopOnNextGO }, set: { var c = cue; c.stopOnNextGO = $0; model.updateCue(c) }))
                        .toggleStyle(.switch).labelsHidden().controlSize(.small)
                }
            }
            .frame(width: 130, alignment: .leading)
            HStack(spacing: 8) {
                Button { model.moveCue(cue.id, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0)
                Button { model.moveCue(cue.id, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == (model.show?.cues.count ?? 1) - 1)
                Button { model.deleteCue(cue.id) } label: { Image(systemName: "trash") }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted)
            .frame(width: 84, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 8).fill(isPlaying ? Color(red: 0.09, green: 0.16, blue: 0.11)
                                                            : isNext ? Color(red: 0.09, green: 0.13, blue: 0.18)
                                                            : silence ? Color(white: 0.095) : Color(white: 0.11)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(isNext ? Theme.accent : (silence ? Color(white: 0.2) : Color.clear),
                                                          style: StrokeStyle(lineWidth: 1, dash: silence && !isNext ? [4, 3] : [])))
    }
}

/// Progress of the preview: click or drag to jump (e.g. to check the ending).
struct PreviewScrubber: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let _ = model.clock
        let t = model.previewTime
        let f = t.total > 0 ? t.elapsed / t.total : 0
        HStack(spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(white: 0.2))
                    Capsule().fill(Theme.accent).frame(width: g.size.width * f)
                    Circle().fill(Color.white).frame(width: 10, height: 10)
                        .offset(x: g.size.width * f - 5)
                }
                .frame(height: 4)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    model.seekPreview(v.location.x / max(g.size.width, 1))
                })
            }
            .frame(height: 20)
            Text(formatTime(t.elapsed) + " / " + formatTime(t.total))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .fixedSize()
        }
        .help(T("Click to jump", "Klik om te springen"))
    }
}
