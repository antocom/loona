import SwiftUI
import AppKit
import AVFoundation

private final class VideoCanvas: NSView {
    override func makeBackingLayer() -> CALayer { AVPlayerLayer() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        (layer as? AVPlayerLayer)?.videoGravity = .resizeAspect
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private struct VideoSurface: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> NSView {
        let view = VideoCanvas(frame: .zero)
        (view.layer as? AVPlayerLayer)?.player = player
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if let layer = view.layer as? AVPlayerLayer, layer.player !== player { layer.player = player }
    }

    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        (view.layer as? AVPlayerLayer)?.player = nil
    }
}

private struct PlayerIcon: View {
    let symbol: String
    let label: String
    var emphasized = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: emphasized ? 22 : 17, weight: .semibold))
                .foregroundStyle(emphasized ? LoonaStyle.background : .white)
                .frame(width: emphasized ? 50 : 38, height: emphasized ? 50 : 38)
                .background(emphasized ? LoonaStyle.accent : .white.opacity(0.10), in: Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct PlayerScreen: View {
    @EnvironmentObject private var store: AppStore
    let close: () -> Void
    let retry: () -> Void
    @State private var controlsVisible = true
    @State private var activity = UUID()
    @State private var scrubbing = false
    @State private var scrubTime = 0.0
    @State private var volumeEditing = false
    @State private var subtitleSearchVisible = false
    @State private var subtitleSyncVisible = false
    @State private var subtitleStyleVisible = false

    private func reveal() {
        controlsVisible = true
        activity = UUID()
    }

    private func timeString(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        if total >= 3600 { return String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60) }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        ZStack {
            Color.black
            VideoSurface(player: store.player)
                .onTapGesture { reveal() }

            SubtitleOverlay(store: store, controlsVisible: controlsVisible)
                .allowsHitTesting(false)

            if store.playbackPhase == .loading {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large).tint(LoonaStyle.accent)
                    Text("Caricamento…").font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                }
                .allowsHitTesting(false)
            }

            if store.playbackPhase == .failed {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 30)).foregroundStyle(LoonaStyle.accent)
                    Text("Riproduzione non riuscita").font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
                    Text(store.playbackError ?? "Impossibile aprire il video.")
                        .font(.system(size: 14)).foregroundStyle(LoonaStyle.muted)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Riprova", action: retry).buttonStyle(LoonaActionStyle(primary: true))
                        Button("Torna alla libreria", action: close).buttonStyle(LoonaActionStyle())
                    }
                }
                .padding(26).frame(maxWidth: 480)
                .background(LoonaStyle.panel.opacity(0.97), in: RoundedRectangle(cornerRadius: 20))
                .padding(24)
            }

            if store.playbackPhase != .failed {
                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    bottomBar
                }
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
                .animation(.easeInOut(duration: 0.22), value: controlsVisible)
            } else {
                VStack { HStack { PlayerIcon(symbol: "chevron.left", label: "Torna alla libreria", action: close); Spacer() }; Spacer() }
                    .padding(.leading, 80).padding(.top, 16)
            }
            if let error = store.subtitleError {
                VStack {
                    Spacer()
                    HStack {
                        Text(error)
                        Button("Chiudi") { store.subtitleError = nil }
                    }.padding(12).background(LoonaStyle.panel, in: Capsule())
                }.padding(.bottom, 160)
            }
            if subtitleStyleVisible {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Aspetto sottotitoli").font(.title2.bold())
                        Spacer()
                        Button("Chiudi") { subtitleStyleVisible = false; reveal() }
                    }
                    SubtitleAppearanceControls()
                }
                .padding(24).frame(maxWidth: 440)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
            if subtitleSyncVisible {
                SubtitleSyncPanel(store: store) {
                    subtitleSyncVisible = false
                    reveal()
                }
                .padding(24)
            }
            if subtitleSearchVisible {
                SubtitleSearchPanel(store: store) {
                    subtitleSearchVisible = false
                    reveal()
                }
                .padding(24)
            }
        }
        .background(.black)
        .onContinuousHover { phase in
            if case .active = phase { reveal() }
        }
        .onChange(of: store.playbackPhase) { _ in reveal() }
        .onExitCommand(perform: close)
        .task(id: activity) {
            do { try await Task.sleep(nanoseconds: 3_500_000_000) } catch { return }
            if store.playbackPhase == .playing && !scrubbing && !volumeEditing && !subtitleSearchVisible && !subtitleSyncVisible && !subtitleStyleVisible { controlsVisible = false }
        }
        .task(id: "\(store.playbackAttempt)|\(store.playbackPhase)") {
            guard store.playbackPhase == .loading else { return }
            do { try await Task.sleep(nanoseconds: 45_000_000_000) } catch { return }
            store.playbackTimedOut()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            PlayerIcon(symbol: "chevron.left", label: "Torna alla libreria", action: close)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.playingItem?.title ?? "Riproduzione")
                    .font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                if let subtitle = store.playingItem?.subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(.white.opacity(0.72))
                }
            }
            Spacer()
            Image(systemName: "play.rectangle.fill").foregroundStyle(LoonaStyle.accent)
            Text("Loona").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.leading, 80).padding(.trailing, 22).padding(.top, 12).padding(.bottom, 30)
        .background(LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            Slider(value: Binding(
                get: { scrubbing ? scrubTime : min(store.playbackTime, max(1, store.playbackDuration)) },
                set: { scrubTime = $0 }
            ), in: 0...max(1, store.playbackDuration), onEditingChanged: { editing in
                scrubbing = editing
                if editing { scrubTime = store.playbackTime }
                else { store.seek(to: scrubTime); reveal() }
            })
            .tint(LoonaStyle.accent)
            .disabled(store.playbackDuration <= 0)
            .accessibilityLabel("Posizione di riproduzione")

            HStack(spacing: 12) {
                Text(timeString(scrubbing ? scrubTime : store.playbackTime))
                    .monospacedDigit().foregroundStyle(.white)
                Text("/ \(timeString(store.playbackDuration))")
                    .monospacedDigit().foregroundStyle(.white.opacity(0.65))
                Spacer(minLength: 8)
                PlayerIcon(symbol: "gobackward.10", label: "Indietro di 10 secondi") {
                    store.seek(to: store.playbackTime - 10); reveal()
                }
                .keyboardShortcut(.leftArrow, modifiers: [])
                PlayerIcon(symbol: store.playbackPhase == .playing || store.playbackPhase == .loading ? "pause.fill" : "play.fill",
                           label: store.playbackPhase == .playing || store.playbackPhase == .loading ? "Pausa" : "Riproduci",
                           emphasized: true) {
                    store.togglePlayback(); reveal()
                }
                .keyboardShortcut(.space, modifiers: [])
                PlayerIcon(symbol: "goforward.10", label: "Avanti di 10 secondi") {
                    store.seek(to: store.playbackTime + 10); reveal()
                }
                .keyboardShortcut(.rightArrow, modifiers: [])
                Spacer(minLength: 8)
                PlayerIcon(symbol: store.muted || store.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                           label: store.muted ? "Attiva audio" : "Disattiva audio") {
                    if store.volume == 0 { store.setVolume(0.5) }
                    else { store.setMuted(!store.muted) }
                    reveal()
                }
                Slider(value: Binding(get: { store.muted ? 0 : store.volume }, set: { store.setVolume($0) }),
                       in: 0...1, onEditingChanged: { volumeEditing = $0; reveal() })
                    .frame(width: 80).tint(LoonaStyle.accent).accessibilityLabel("Volume")
                Menu {
                    if let current = store.audioTracks.first(where: { $0.id == store.audioSelection }) {
                        Text("Attivo: " + current.name)
                        Divider()
                    }
                    if store.audioTracks.isEmpty { Text("Nessuna traccia audio disponibile") }
                    ForEach(store.audioTracks) { track in
                        Button {
                            store.selectAudio(track.id)
                            reveal()
                        } label: {
                            if store.audioSelection == track.id { Label(track.name, systemImage: "checkmark") }
                            else { Text(track.name) }
                        }
                    }
                } label: {
                    Label("Audio", systemImage: "waveform")
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(.white.opacity(0.10), in: Capsule())
                }.menuStyle(.borderlessButton).fixedSize()
                Menu {
                    if let current = store.subtitleTracks.first(where: { $0.id == store.subtitleSelection }) {
                        Text("Attivo: " + current.name)
                        Divider()
                    }
                    Button {
                        store.selectSubtitle(nil)
                        reveal()
                    } label: {
                        if store.subtitleSelection == nil && store.externalSubtitleName == nil {
                            Label("Disattivati", systemImage: "checkmark")
                        } else { Text("Disattivati") }
                    }
                    ForEach(store.subtitleTracks) { track in
                        Button {
                            store.selectSubtitle(track.id)
                            reveal()
                        } label: {
                            if store.subtitleSelection == track.id && store.externalSubtitleName == nil {
                                Label(track.name, systemImage: "checkmark")
                            } else { Text(track.name) }
                        }
                    }
                    if let name = store.externalSubtitleName { Label(name, systemImage: "checkmark") }
                    Divider()
                    Button("Aspetto sottotitoli…") { subtitleStyleVisible = true; reveal() }
                    Button("Sincronizza sottotitoli…") {
                        subtitleSyncVisible = true
                        reveal()
                    }
                    if store.playbackSourceID != nil {
                        Divider()
                        Button("Cerca sottotitoli online…") {
                            subtitleSearchVisible = true
                            reveal()
                        }
                    }
                } label: {
                    Label("Sottotitoli", systemImage: "captions.bubble")
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(.white.opacity(0.10), in: Capsule())
                }.menuStyle(.borderlessButton).fixedSize()
                PlayerIcon(symbol: "arrow.up.left.and.arrow.down.right", label: "Schermo intero") {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                    reveal()
                }
                .keyboardShortcut("f", modifiers: [.control, .command])
            }
            .font(.system(size: 13, weight: .medium))
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 20)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.88)], startPoint: .top, endPoint: .bottom))
    }
}

private struct SubtitleOverlay: View {
    @ObservedObject var store: AppStore
    let controlsVisible: Bool
    @AppStorage("subtitlePosition") private var position = 0.08

    var body: some View {
        if store.hasSubtitleOverlay {
          TimelineView(.animation(minimumInterval: 1.0 / 60, paused: store.playbackPhase != .playing)) { _ in
            let time = store.player?.currentTime().seconds ?? store.playbackTime
            if time.isFinite, let text = store.subtitleText(at: time) {
                GeometryReader { geometry in
                    VStack {
                        Spacer()
                        StyledSubtitleText(text: text)
                            .padding(.bottom, max(geometry.size.height * position, controlsVisible ? 145 : 24))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 40)
                }
            }
          }
        }
    }
}

private struct SubtitleSyncPanel: View {
    @ObservedObject var store: AppStore
    let close: () -> Void
    @State private var entry = ""

    private func update(_ value: Int) {
        store.setSubtitleDelay(value)
        entry = String(store.subtitleDelay)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Sincronizza sottotitoli").font(.title2.bold())
                Spacer()
                Button("Chiudi", action: close)
            }
            Text("Valori positivi ritardano i sottotitoli, negativi li anticipano.")
                .font(.callout).foregroundStyle(.secondary)
            if let selection = store.subtitleSelection,
               let track = store.subtitleTracks.first(where: { $0.id == selection }),
               track.serverIndex != nil && !track.textSubtitle {
                Text("I sottotitoli impressi nel video non possono essere sincronizzati. Se disponibile, scegli una traccia di testo.")
                    .font(.callout).foregroundStyle(.orange)
            }
            HStack {
                Button("− 10 ms") { update(store.subtitleDelay - 10) }
                Text("\(store.subtitleDelay) ms").monospacedDigit().font(.title3.bold())
                    .frame(minWidth: 105)
                Button("+ 10 ms") { update(store.subtitleDelay + 10) }
            }
            HStack {
                TextField("Millisecondi", text: $entry)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 105)
                    .onSubmit { if let value = Int(entry) { update(value) } }
                Button("Applica") { if let value = Int(entry) { update(value) } }
                Button("Azzera") { update(0) }
            }
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .onAppear { entry = String(store.subtitleDelay) }
    }
}

private struct SubtitleSearchPanel: View {
    @ObservedObject var store: AppStore
    let close: () -> Void
    @State private var language = "ita"
    @State private var results: [RemoteSubtitle] = []
    @State private var busy = false
    @State private var searched = false
    @State private var message = ""

    var body: some View {
        VStack {
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Sottotitoli online").font(.title2.bold())
                        Spacer()
                        Button("Chiudi", action: close)
                    }
                    Text("La ricerca usa i provider configurati su Emby. Il download aggiunge il sottotitolo alla libreria del server.")
                        .font(.callout).foregroundStyle(LoonaStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Picker("Lingua", selection: $language) {
                            ForEach(subtitleLanguages) { entry in
                                Text(entry.name).tag(entry.code)
                            }
                        }
                        Button("Cerca") { Task { await search() } }.disabled(busy)
                    }
                    if busy { ProgressView() }
                    if !message.isEmpty { Text(message).foregroundStyle(LoonaStyle.muted) }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(results) { result in
                                Button {
                                    Task { await download(result) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(result.title)
                                            Text([result.ProviderName, result.IsHashMatch == true ? "Corrispondenza esatta" : nil,
                                                  result.IsHearingImpaired == true ? "SDH" : nil].compactMap { $0 }.joined(separator: " · "))
                                                .font(.caption).foregroundStyle(LoonaStyle.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.down.circle")
                                    }
                                }.buttonStyle(LoonaActionStyle()).disabled(busy)
                            }
                        }
                    }.frame(maxHeight: 280)
                }
                .padding(22).frame(width: 440)
                .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 18))
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.55))
        .buttonStyle(LoonaActionStyle())
    }

    private func search() async {
        guard let item = store.playingItem, let source = store.playbackSourceID else { return }
        busy = true
        defer { busy = false }
        message = ""
        results = []
        do {
            results = try await store.emby.searchSubtitles(itemID: item.id, sourceID: source, language: language)
            searched = true
            if results.isEmpty { message = "Nessun sottotitolo trovato per questa lingua." }
        } catch { message = error.localizedDescription }
    }

    private func download(_ result: RemoteSubtitle) async {
        busy = true
        defer { busy = false }
        do {
            try await store.useDownloadedSubtitle(result)
            close()
        } catch { message = error.localizedDescription }
    }
}
