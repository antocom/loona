import SwiftUI
import AppKit
import AVFoundation
import Combine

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
    let fill: Bool
    let look: VideoLook
    let compareOriginal: Bool

    private func applyFilters(to layer: CALayer) {
        let filters = compareOriginal ? [] : look.filters
        if filters.isEmpty {
            layer.filters = nil
        } else {
            layer.filters = filters
        }
        layer.setNeedsDisplay()
    }

    func makeNSView(context: Context) -> NSView {
        let view = VideoCanvas(frame: .zero)
        (view.layer as? AVPlayerLayer)?.player = player
        (view.layer as? AVPlayerLayer)?.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        if let layer = view.layer { applyFilters(to: layer) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if let layer = view.layer as? AVPlayerLayer {
            if layer.player !== player { layer.player = player }
            layer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        }
        if let layer = view.layer { applyFilters(to: layer) }
    }

    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        (view.layer as? AVPlayerLayer)?.player = nil
    }
}

private struct PlayerIcon: View {
    let symbol: String
    let label: String
    var emphasized = false
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: emphasized ? 22 : 17, weight: .semibold))
                .foregroundStyle(emphasized ? LoonaStyle.background : (active ? LoonaStyle.accent : .white))
                .frame(width: emphasized ? 50 : 38, height: emphasized ? 50 : 38)
                .background(emphasized ? LoonaStyle.accent : (active ? LoonaStyle.accent.opacity(0.22) : .white.opacity(0.10)), in: Circle())
                .overlay(Circle().strokeBorder(active ? LoonaStyle.accent.opacity(0.55) : .clear))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct PlayerPillButton: View {
    let title: String
    let symbol: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .padding(.horizontal, 12).frame(height: 38)
                .foregroundStyle(active ? LoonaStyle.background : .white)
                .background(active ? LoonaStyle.accent : .white.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

private struct MoonThumb: View {
    let active: Bool

    var body: some View {
        let radius: CGFloat = active ? 14 : 12
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 1.0, green: 0.98, blue: 1.0),
                             Color(red: 0.82, green: 0.74, blue: 1.0),
                             Color(red: 0.58, green: 0.49, blue: 0.88)],
                    center: UnitPoint(x: 0.32, y: 0.28), startRadius: 1, endRadius: radius * 1.6))
            // Craters
            Circle().fill(Color(red: 0.36, green: 0.27, blue: 0.62).opacity(0.55))
                .frame(width: radius * 0.46, height: radius * 0.46)
                .offset(x: -radius * 0.36, y: -radius * 0.24)
            Circle().fill(Color(red: 0.36, green: 0.27, blue: 0.62).opacity(0.48))
                .frame(width: radius * 0.34, height: radius * 0.34)
                .offset(x: radius * 0.30, y: radius * 0.26)
            Circle().fill(Color(red: 0.36, green: 0.27, blue: 0.62).opacity(0.42))
                .frame(width: radius * 0.23, height: radius * 0.23)
                .offset(x: radius * 0.12, y: -radius * 0.48)
            Circle().fill(Color(red: 0.36, green: 0.27, blue: 0.62).opacity(0.38))
                .frame(width: radius * 0.20, height: radius * 0.20)
                .offset(x: -radius * 0.16, y: radius * 0.48)
        }
        .frame(width: radius * 2, height: radius * 2)
        .overlay(Circle().strokeBorder(.white.opacity(active ? 0.85 : 0.45), lineWidth: active ? 1.4 : 1))
        .shadow(color: LoonaStyle.accent.opacity(active ? 0.95 : 0.45), radius: active ? 16 : 7)
        .shadow(color: LoonaStyle.mint.opacity(active ? 0.45 : 0.12), radius: active ? 9 : 3)
        .scaleEffect(active ? 1.08 : 1)
        .animation(.easeOut(duration: 0.16), value: active)
        .frame(width: 38, height: 38)
    }
}

private struct MoonSeekBar: View {
    @ObservedObject var store: AppStore
    let chapters: [MediaChapter]
    @Binding var scrubbing: Bool
    @Binding var scrubTime: Double
    let onReveal: () -> Void
    @State private var hovered = false

    private let inset: CGFloat = 20
    private let barHeight: CGFloat = 46

    private func fraction(width: CGFloat, value: Double) -> Double {
        let usable = max(1, width - inset * 2)
        return min(1, max(0, (value - inset) / usable))
    }

    private func time(at x: CGFloat, width: CGFloat) -> Double {
        let usable = max(1, width - inset * 2)
        let ratio = min(1, max(0, (x - inset) / usable))
        return ratio * max(1, store.playbackDuration)
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let usable = max(1, width - inset * 2)
            let total = max(1, store.playbackDuration)
            let current = scrubbing ? scrubTime : min(store.playbackTime, total)
            let value = min(1, max(0, current / total))
            let enabled = store.playbackDuration > 0
            let x = inset + usable * value
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(enabled ? 0.16 : 0.08))
                    .frame(height: 4)
                    .padding(.horizontal, inset)
                if enabled && value > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.49, blue: 0.94),
                                                      LoonaStyle.accent,
                                                      Color(red: 0.93, green: 0.90, blue: 1.0)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: usable * value, height: 4)
                        .padding(.leading, inset)
                        .shadow(color: LoonaStyle.accent.opacity(0.45), radius: 6)
                }
                ForEach(chapters) { chapter in
                    if enabled && chapter.start > 0 && chapter.start < total {
                        Capsule()
                            .fill(.white.opacity(0.40))
                            .frame(width: 2, height: 10)
                            .position(x: inset + usable * (chapter.start / total), y: barHeight / 2)
                    }
                }
                MoonThumb(active: hovered || scrubbing)
                    .position(x: min(width - inset, max(inset, x)), y: barHeight / 2)
            }
            .frame(width: width, height: barHeight)
            .contentShape(Rectangle())
            .onHover { inside in
                hovered = inside
                if inside { onReveal() }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard store.playbackDuration > 0 else { return }
                        if !scrubbing {
                            scrubbing = true
                            scrubTime = store.playbackTime
                        }
                        scrubTime = time(at: drag.location.x, width: width)
                        onReveal()
                    }
                    .onEnded { drag in
                        guard store.playbackDuration > 0 else { return }
                        let target = time(at: drag.location.x, width: width)
                        scrubTime = target
                        scrubbing = false
                        store.seek(to: target)
                        onReveal()
                    }
            )
            .opacity(enabled ? 1 : 0.6)
        }
        .frame(height: barHeight)
        .accessibilityLabel("Posizione di riproduzione")
        .accessibilityValue("\(Int((store.playbackTime / max(1, store.playbackDuration)) * 100))%")
    }
}

private enum PlayerMenu: Equatable {
    case audio, subtitles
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
    @State private var experienceVisible = false
    @State private var openMenu: PlayerMenu? = nil
    @State private var hiddenCursor = false
    @State private var infoVisible = false
    @State private var infoTab = 0
    @State private var infoPeople: [EmbyPerson] = []

    private func reveal() {
        controlsVisible = true
        activity = UUID()
    }

    private func updateCursor() {
        let fullscreen = NSApp.keyWindow?.styleMask.contains(.fullScreen) ?? false
        let shouldHide = fullscreen && !controlsVisible && store.playbackPhase == .playing && openMenu == nil
        if shouldHide && !hiddenCursor {
            NSCursor.hide()
            hiddenCursor = true
        } else if !shouldHide && hiddenCursor {
            NSCursor.unhide()
            hiddenCursor = false
        }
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
            VideoSurface(player: store.player, fill: store.fillScreen,
                         look: store.videoLook, compareOriginal: store.compareVideoLook)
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
            if let openMenu {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        playerMenuPanel(openMenu)
                    }
                }
                .padding(.trailing, 24)
                .padding(.bottom, 132)
                .zIndex(4)
            }
            if let hint = store.skipHint {
                Text(hint)
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                    .allowsHitTesting(false)
            }
            if let action = SmartPlayback.chapterAction(at: store.playbackTime, chapters: store.chapters, autoSkip: store.autoSkip) {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action.label) {
                            store.skipChapter(action)
                            reveal()
                        }
                        .buttonStyle(LoonaActionStyle(primary: true))
                        .padding(.trailing, 24)
                        .padding(.bottom, controlsVisible ? 132 : 24)
                    }
                }
                .zIndex(3)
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
            if experienceVisible {
                experiencePanel
                    .padding(24)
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
            if infoVisible {
                VStack {
                    Spacer()
                    infoPanel
                }
                .padding(.bottom, 24)
                .zIndex(5)
            }
        }
        .background(.black)
        .onContinuousHover { phase in
            if case .active = phase { reveal() }
        }
        .onChange(of: store.playbackPhase) { _ in
            reveal()
            updateCursor()
        }
        .onChange(of: controlsVisible) { _ in updateCursor() }
        .onChange(of: openMenu) { _ in updateCursor() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            if hiddenCursor { NSCursor.unhide(); hiddenCursor = false }
        }
        .onExitCommand {
            if infoVisible { infoVisible = false; reveal() }
            else if experienceVisible { experienceVisible = false; reveal() }
            else if openMenu != nil { openMenu = nil; reveal() }
            else { close() }
        }
        .onDisappear {
            if hiddenCursor { NSCursor.unhide(); hiddenCursor = false }
        }
        .task(id: activity) {
            do { try await Task.sleep(nanoseconds: 3_500_000_000) } catch { return }
            if store.playbackPhase == .playing && !scrubbing && !volumeEditing && openMenu == nil &&
                !subtitleSearchVisible && !subtitleSyncVisible && !subtitleStyleVisible && !experienceVisible && !infoVisible {
                controlsVisible = false
            }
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
                if let item = store.playingItem {
                    MediaLogoTitle(item: item, fontSize: 19, maxWidth: 240, maxHeight: 46)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle).font(.system(size: 13)).foregroundStyle(.white.opacity(0.72))
                    }
                } else {
                    Text("Riproduzione").font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                }
            }
            Spacer()
            HStack(spacing: 8) {
                LoonaMark(size: 27)
                Text("Loona").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
            }
        }
        .padding(.leading, 80).padding(.trailing, 22).padding(.top, 12).padding(.bottom, 30)
        .background(LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))
    }

    private func menuRow(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? LoonaStyle.accent : LoonaStyle.muted.opacity(0.45))
                Text(title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
                    .foregroundStyle(LoonaStyle.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(selected ? LoonaStyle.accent.opacity(0.15) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected ? LoonaStyle.accent.opacity(0.35) : .clear))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func menuAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(LoonaStyle.accent).frame(width: 18)
                Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(LoonaStyle.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func playerMenuPanel(_ menu: PlayerMenu) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: menu == .audio ? "waveform" : "captions.bubble")
                    .foregroundStyle(LoonaStyle.accent)
                Text(menu == .audio ? "Traccia audio" : "Sottotitoli")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Spacer()
                Button {
                    openMenu = nil
                    reveal()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LoonaStyle.muted)
                        .frame(width: 26, height: 26)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chiudi")
            }
            .padding(.bottom, 2)
            if menu == .audio {
                if store.audioTracks.isEmpty {
                    Text("Nessuna traccia audio disponibile")
                        .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                        .padding(.vertical, 8)
                } else {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(store.audioTracks) { track in
                                menuRow(track.name, selected: store.audioSelection == track.id) {
                                    store.selectAudio(track.id)
                                    openMenu = nil
                                    reveal()
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                }
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        menuRow("Disattivati",
                                selected: store.subtitleSelection == nil && store.externalSubtitleName == nil) {
                            store.selectSubtitle(nil)
                            openMenu = nil
                            reveal()
                        }
                        ForEach(store.subtitleTracks) { track in
                            menuRow(track.name,
                                    selected: store.subtitleSelection == track.id && store.externalSubtitleName == nil) {
                                store.selectSubtitle(track.id)
                                openMenu = nil
                                reveal()
                            }
                        }
                        if let name = store.externalSubtitleName {
                            menuRow(name, selected: true) {}
                        }
                    }
                }
                .frame(maxHeight: 230)
                Divider().overlay(.white.opacity(0.10))
                VStack(spacing: 4) {
                    menuAction("Aspetto sottotitoli…", symbol: "textformat") {
                        openMenu = nil
                        subtitleStyleVisible = true
                        reveal()
                    }
                    menuAction("Sincronizza sottotitoli…", symbol: "timer") {
                        openMenu = nil
                        subtitleSyncVisible = true
                        reveal()
                    }
                    if store.playbackSourceID != nil {
                        menuAction("Cerca sottotitoli online…", symbol: "magnifyingglass") {
                            openMenu = nil
                            subtitleSearchVisible = true
                            reveal()
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 330, alignment: .leading)
        .background(LoonaStyle.panel.opacity(0.98), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.55), radius: 20, y: 10)
        .shadow(color: LoonaStyle.accent.opacity(0.10), radius: 14)
    }

    private func rateText(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))×" : String(format: "%g×", value)
    }

    private func diagnosticRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(LoonaStyle.muted)
                .frame(width: 104, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var experiencePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Esperienza").font(.title2.bold())
                Spacer()
                Button("Chiudi") { experienceVisible = false; reveal() }
            }
            Text("Velocità").font(.caption).foregroundStyle(LoonaStyle.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                    PlayerPillButton(title: rateText(value), symbol: "speedometer",
                                     active: abs(store.playbackRate - value) < 0.01) {
                        store.setPlaybackRate(value)
                    }
                }
            }
            Text("La voce resta intonata.").font(.caption2).foregroundStyle(LoonaStyle.muted)
            Toggle("Riempi schermo (taglia bande nere)",
                   isOn: Binding(get: { store.fillScreen }, set: { store.setFillScreen($0) }))
            Toggle("Salta sigla, riepilogo e titoli di coda",
                   isOn: Binding(get: { store.autoSkip }, set: { store.setAutoSkip($0) }))
            Text("Se c'è una scena dopo i titoli, Loona non salta i titoli.")
                .font(.caption2).foregroundStyle(LoonaStyle.muted)
            Toggle("Continua su un altro dispositivo",
                   isOn: Binding(get: { store.handoffEnabled }, set: { store.setHandoffEnabled($0) }))
            Text("Salva qui il punto di riproduzione per riprenderlo da un altro Loona.")
                .font(.caption2).foregroundStyle(LoonaStyle.muted)
            Text("Immagine").font(.caption).foregroundStyle(LoonaStyle.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(VideoLook.all) { look in
                    PlayerPillButton(title: look.name, symbol: "camera.filters",
                                     active: store.videoLook.id == look.id) {
                        store.setVideoLook(look.id)
                    }
                }
            }
            if !store.videoLook.isDefault {
                Toggle("Confronta prima/dopo",
                       isOn: Binding(get: { store.compareVideoLook },
                                     set: { store.compareVideoLook = $0 }))
                Text("Mostra il video originale senza effetto.")
                    .font(.caption2).foregroundStyle(LoonaStyle.muted)
            }
            Text("Voce").font(.caption).foregroundStyle(LoonaStyle.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(DialogueBoost.allCases) { level in
                    PlayerPillButton(title: level.name, symbol: "waveform",
                                     active: store.dialogueBoost == level) {
                        store.setDialogueBoost(level)
                    }
                }
            }
            Text(store.dialogueBoost.detail).font(.caption2).foregroundStyle(LoonaStyle.muted)
            if !store.chapters.isEmpty {
                Text("Capitoli").font(.caption).foregroundStyle(LoonaStyle.muted)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(store.chapters) { chapter in
                            Button {
                                store.seek(to: chapter.start)
                                experienceVisible = false
                                reveal()
                            } label: {
                                HStack {
                                    Text(chapter.name.isEmpty ? "Capitolo" : chapter.name)
                                        .font(.system(size: 13))
                                    Spacer()
                                    Text(timeString(chapter.start))
                                        .font(.system(size: 12)).foregroundStyle(LoonaStyle.muted)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 4)
                        }
                    }
                }
                .frame(maxHeight: 110)
            }
            Divider().overlay(.white.opacity(0.12))
            Text("Diagnostica").font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                diagnosticRow("Origine", store.sourceDescription)
                diagnosticRow("Risoluzione", store.resolutionDescription)
                diagnosticRow("Decoder", "Decodifica di sistema AVFoundation.")
                diagnosticRow("Velocità", rateText(store.playbackRate))
                diagnosticRow("Schermo", store.fillScreen ? "Riempito, bande nere tagliate" : "Adattato con bande nere")
                diagnosticRow("Stato", store.playbackPhase == .playing ? "In riproduzione" : "In pausa")
                diagnosticRow("Handoff", store.handoffEnabled ? "Attivo" : "Spento")
                diagnosticRow("Immagine", store.videoLook.isDefault ? "Originale" : store.videoLook.name)
                diagnosticRow("Voce", store.dialogueBoostDescription)
            }
        }
        .padding(24)
        .frame(maxWidth: 460)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    private func openInfo() {
        infoVisible = true
        reveal()
        guard let item = store.playingItem, item.isRemote else { return }
        Task { @MainActor in
            if let details = try? await store.emby.details(item) {
                infoPeople = details.People ?? []
            }
        }
    }

    private func infoTabButton(_ title: String, index: Int) -> some View {
        Button {
            infoTab = index
        } label: {
            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(infoTab == index ? LoonaStyle.text : LoonaStyle.muted)
                .padding(.horizontal, 18).padding(.vertical, 7)
                .background(infoTab == index ? LoonaStyle.accent.opacity(0.28) : Color.clear,
                            in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var infoPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Trama e cast").font(.system(size: 20, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Spacer()
                Button("Chiudi") { infoVisible = false; reveal() }
            }
            HStack(spacing: 6) {
                infoTabButton("Trama", index: 0)
                infoTabButton("Cast", index: 1)
                Spacer()
            }
            .padding(4)
            .background(.white.opacity(0.05), in: Capsule())
            if infoTab == 0 {
                ScrollView {
                    Text((store.playingItem?.overview?.isEmpty == false)
                         ? store.playingItem!.overview! : "Nessuna trama disponibile.")
                        .font(.system(size: 14)).foregroundStyle(LoonaStyle.text.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 260)
            } else if infoPeople.isEmpty {
                Text("Nessun cast disponibile.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 154), spacing: 10, alignment: .leading)],
                              alignment: .leading, spacing: 10) {
                        ForEach(infoPeople) { person in
                            let role = CreditSource.emby(person).role
                            VStack(alignment: .leading, spacing: 3) {
                                Text(person.Name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(LoonaStyle.text)
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                if !role.isEmpty {
                                    Text(role)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(LoonaStyle.muted)
                                        .lineLimit(2).multilineTextAlignment(.leading)
                                }
                            }
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.08)))
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(LoonaStyle.panel.opacity(0.98), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.55), radius: 22, y: 10)
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            MoonSeekBar(store: store, chapters: store.chapters, scrubbing: $scrubbing, scrubTime: $scrubTime) { reveal() }
                .disabled(store.playbackDuration <= 0)

            ZStack {
                HStack(spacing: 12) {
                    Text(timeString(scrubbing ? scrubTime : store.playbackTime))
                        .monospacedDigit().foregroundStyle(.white)
                    Text("/ \(timeString(store.playbackDuration))")
                        .monospacedDigit().foregroundStyle(.white.opacity(0.65))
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
                    PlayerIcon(symbol: "arrow.up.left.and.arrow.down.right", label: "Schermo intero") {
                        NSApp.keyWindow?.toggleFullScreen(nil)
                        reveal()
                    }
                    .keyboardShortcut("f", modifiers: [.control, .command])
                }
                HStack(spacing: 10) {
                    PlayerIcon(symbol: "sparkles", label: "Esperienza", active: experienceVisible) {
                        experienceVisible = true
                        reveal()
                    }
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
                    PlayerIcon(symbol: "waveform", label: "Audio", active: openMenu == .audio) {
                        openMenu = openMenu == .audio ? nil : .audio
                        reveal()
                    }
                    PlayerIcon(symbol: "captions.bubble", label: "Sottotitoli", active: openMenu == .subtitles) {
                        openMenu = openMenu == .subtitles ? nil : .subtitles
                        reveal()
                    }
                    PlayerIcon(symbol: "info.circle", label: "Trama e cast", active: infoVisible) {
                        openInfo()
                    }
                }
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
            Divider().overlay(.white.opacity(0.12))
            HStack {
                Button(store.subtitleSyncBusy ? "Analisi…" : "Allinea automaticamente") {
                    store.alignSubtitles()
                }
                .disabled(store.subtitleSyncBusy)
                Spacer()
                Toggle("Allinea da solo i file locali", isOn: Binding(
                    get: { store.autoSubtitleSync },
                    set: { store.setAutoSubtitleSync($0) }))
                    .toggleStyle(.switch)
            }
            if let status = store.subtitleSyncStatus {
                Text(status).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Loona confronta l'inizio delle battute con l'audio dei primi 4 minuti. Funziona con i sottotitoli di testo.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
