import SwiftUI
import AVKit
import UniformTypeIdentifiers

enum PlaybackPhase: Equatable {
    case loading, playing, paused, ended, failed
}

struct PlayerTrack: Identifiable {
    let id: Int
    let name: String
}

@MainActor
final class AppStore: ObservableObject {
    @Published var local: [MediaItem] = []
    @Published var remote: [MediaItem] = []
    @Published var connected = false
    @Published var busy = false
    @Published var error: String?
    @Published var notice: String?
    @Published var selected: MediaItem?
    @Published var player: AVPlayer?
    @Published var playingItem: MediaItem?
    @Published private(set) var playbackPhase: PlaybackPhase = .loading
    @Published private(set) var playbackError: String?
    @Published private(set) var playbackTime = 0.0
    @Published private(set) var playbackDuration = 0.0
    @Published private(set) var playbackAttempt = UUID()
    @Published private(set) var volume = UserDefaults.standard.object(forKey: "playerVolume") as? Double ?? 0.8
    @Published private(set) var muted = false
    @Published private(set) var audioTracks: [PlayerTrack] = []
    @Published private(set) var subtitleTracks: [PlayerTrack] = []
    @Published private(set) var audioSelection: Int?
    @Published private(set) var subtitleSelection: Int?
    @Published private(set) var canDisableSubtitles = false
    let emby = EmbyService()
    private var stream: EmbyService.Stream?
    private var observer: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var recovering = false
    private var audioGroup: AVMediaSelectionGroup?
    private var subtitleGroup: AVMediaSelectionGroup?
    private var itemObservation: NSKeyValueObservation?
    private var rateObservation: NSKeyValueObservation?
    private var lastReport: Double = -10
    private var generation = UUID()
    private let storage: URL

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Loona", isDirectory: true)
        storage = root.appendingPathComponent("library.json")
        if let data = try? Data(contentsOf: storage),
           let items = try? JSONDecoder().decode([MediaItem].self, from: data) { local = items }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(local).write(to: storage, options: .atomic)
        } catch { self.error = "Salvataggio della libreria non riuscito: " + error.localizedDescription }
    }

    func importFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = "Scegli file video o cartelle da aggiungere alla libreria."
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task {
            let paths = await Task.detached { Self.videoFiles(in: urls) }.value
            var existing = Set(local.compactMap(\.filePath))
            for url in paths where !existing.contains(url.path) {
                existing.insert(url.path)
                local.append(MediaItem(id: UUID().uuidString, title: url.deletingPathExtension().lastPathComponent,
                                       kind: "Video", filePath: url.path))
            }
            local.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            save()
        }
    }

    nonisolated static func videoFiles(in urls: [URL]) -> [URL] {
        let extensions = Set(["mp4", "m4v", "mov", "mkv", "avi", "webm", "ts", "m2ts"])
        var result: [URL] = []
        func add(_ url: URL) {
            if extensions.contains(url.pathExtension.lowercased()) { result.append(url.standardizedFileURL) }
        }
        for url in urls {
            var directory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) else { continue }
            if directory.boolValue {
                if let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                    for case let file as URL in enumerator {
                        if (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { add(file) }
                    }
                }
            } else { add(url) }
        }
        return result
    }

    func removeLocal(_ item: MediaItem) {
        local.removeAll { $0.id == item.id }
        save()
        selected = nil
    }

    func connect(address: String, username: String, password: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await emby.login(address: address, username: username, password: password)
            remote = try await emby.items()
            connected = true
            return true
        } catch {
            emby.disconnect()
            connected = false
            remote = []
            self.error = error.localizedDescription
            return false
        }
    }

    func refresh() async {
        guard connected else { return }
        busy = true
        defer { busy = false }
        do { remote = try await emby.items() } catch { self.error = error.localizedDescription }
    }

    func disconnect() async {
        if playingItem?.isRemote == true { stop() }
        await emby.logout()
        connected = false
        remote = []
        if selected?.isRemote == true { selected = nil }
    }

    func download(_ item: MediaItem) async {
        busy = true
        defer { busy = false }
        do {
            let directory = storage.deletingLastPathComponent().appendingPathComponent("Downloads", isDirectory: true)
            let file = try await emby.download(item, into: directory)
            local.append(MediaItem(id: UUID().uuidString, title: item.title, kind: item.kind,
                                   filePath: file.path, year: item.year, overview: item.overview))
            save()
            notice = "Download completato: \(item.title)"
            selected = nil
        } catch { self.error = error.localizedDescription }
    }

    func toggleWatched(_ item: MediaItem) async {
        let watched = !item.watched
        do {
            if item.isRemote {
                try await emby.setWatched(item, watched: watched)
                if let i = remote.firstIndex(where: { $0.id == item.id }) { remote[i].watched = watched }
            } else {
                if let i = local.firstIndex(where: { $0.id == item.id }) {
                    local[i].watched = watched
                    if !watched { local[i].position = nil }
                }
                save()
            }
        } catch { self.error = error.localizedDescription }
    }

    func play(_ item: MediaItem, forceTranscode: Bool = false) async {
        guard !Task.isCancelled else { return }
        stop()
        let current = UUID()
        generation = current
        playbackAttempt = current
        playingItem = item
        playbackPhase = .loading
        playbackError = nil
        do {
            let asset: AVAsset
            var remoteStream: EmbyService.Stream?
            if let path = item.filePath {
                guard FileManager.default.fileExists(atPath: path) else {
                    throw ClientError.message("Il file non è più disponibile: " + path)
                }
                asset = AVURLAsset(url: URL(fileURLWithPath: path))
            } else {
                let result = try await emby.stream(item, forceTranscode: forceTranscode)
                remoteStream = result
                asset = result.asset
            }
            guard generation == current, !Task.isCancelled else { return }
            stream = remoteStream
            let playerItem = AVPlayerItem(asset: asset)
            let next = AVPlayer(playerItem: playerItem)
            next.volume = Float(volume)
            next.isMuted = muted
            player = next
            Task { await loadTracks(asset: asset, item: playerItem, generation: current) }
            lastReport = -10
            playbackDuration = Double(item.ticks ?? 0) / 10_000_000

            itemObservation = playerItem.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
                let failed = observed.status == .failed
                let message = observed.error?.localizedDescription
                Task { @MainActor in
                    guard let self, self.generation == current, failed else { return }
                    self.handleFailure(message ?? "Il Mac non riesce a riprodurre questo formato.", generation: current)
                }
            }
            rateObservation = next.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
                let status = observed.timeControlStatus
                Task { @MainActor in
                    guard let self, self.generation == current,
                          self.playbackPhase != .failed, self.playbackPhase != .ended else { return }
                    switch status {
                    case .playing: self.playbackPhase = .playing
                    case .waitingToPlayAtSpecifiedRate: self.playbackPhase = .loading
                    case .paused: self.playbackPhase = .paused
                    @unknown default: break
                    }
                }
            }
            endObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: playerItem, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.generation == current else { return }
                    self.playbackPhase = .ended
                    self.reportProgress()
                }
            }
            failureObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: playerItem, queue: .main
            ) { [weak self] notification in
                let message = (notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription
                Task { @MainActor in
                    self?.handleFailure(message ?? "Lo stream si è interrotto.", generation: current)
                }
            }
            observer = next.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
                Task { @MainActor in
                    guard let self, self.generation == current else { return }
                    self.tick(time.seconds)
                }
            }
            if let remoteStream {
                Task { await emby.report("Start", item: item, stream: remoteStream, seconds: 0, paused: false) }
            }
            if let ticks = item.position, ticks > 0, !item.watched {
                let position = Double(ticks) / 10_000_000
                next.seek(to: CMTime(seconds: position, preferredTimescale: 600)) { [weak self, weak next] _ in
                    Task { @MainActor in
                        guard let self, let next, self.generation == current else { return }
                        next.play()
                    }
                }
            } else {
                next.play()
            }
        } catch {
            guard generation == current, !Task.isCancelled else { return }
            playbackError = error.localizedDescription
            playbackPhase = .failed
        }
    }

    private func handleFailure(_ message: String, generation current: UUID) {
        guard generation == current, !recovering else { return }
        if var item = playingItem, item.isRemote, let stream, stream.method != "Transcode" {
            if playbackTime > 0 {
                item.position = Int64(playbackTime * 10_000_000)
                item.watched = false
            }
            recovering = true
            playbackPhase = .loading
            Task {
                guard generation == current else { return }
                await play(item, forceTranscode: true)
            }
        } else {
            playbackError = message
            playbackPhase = .failed
            player?.pause()
        }
    }

    private func loadTracks(asset: AVAsset, item: AVPlayerItem, generation current: UUID) async {
        let audio = try? await asset.loadMediaSelectionGroup(for: .audible)
        let subtitles = try? await asset.loadMediaSelectionGroup(for: .legible)
        guard generation == current else { return }
        audioGroup = audio
        subtitleGroup = subtitles
        if let audio {
            audioTracks = audio.options.enumerated().map { PlayerTrack(id: $0.offset, name: $0.element.displayName) }
            audioSelection = audio.options.firstIndex { $0 == item.currentMediaSelection.selectedMediaOption(in: audio) }
        }
        if let subtitles {
            subtitleTracks = subtitles.options.enumerated().map { PlayerTrack(id: $0.offset, name: $0.element.displayName) }
            subtitleSelection = subtitles.options.firstIndex { $0 == item.currentMediaSelection.selectedMediaOption(in: subtitles) }
            canDisableSubtitles = subtitles.allowsEmptySelection
        }
    }

    func selectAudio(_ index: Int) {
        guard let group = audioGroup, group.options.indices.contains(index) else { return }
        player?.currentItem?.select(group.options[index], in: group)
        audioSelection = index
    }

    func selectSubtitle(_ index: Int?) {
        guard let group = subtitleGroup else { return }
        if let index {
            guard group.options.indices.contains(index) else { return }
            player?.currentItem?.select(group.options[index], in: group)
        } else {
            guard group.allowsEmptySelection else { return }
            player?.currentItem?.select(nil, in: group)
        }
        subtitleSelection = index
    }

    func playbackTimedOut() {
        guard playbackPhase == .loading else { return }
        if player == nil {
            generation = UUID()
            playbackError = "Il server non ha risposto in tempo. Controlla la connessione e riprova."
            playbackPhase = .failed
        } else {
            handleFailure("Il video non risponde. Controlla il server e riprova.", generation: generation)
        }
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, let player else { return }
        playbackTime = max(0, seconds)
        let duration = player.currentItem?.duration.seconds ?? 0
        if duration.isFinite && duration > 0 { playbackDuration = duration }
        if stream != nil && (seconds - lastReport >= 10 || seconds < lastReport) {
            lastReport = seconds
            reportProgress()
        } else if stream == nil, let item = playingItem,
                  let i = local.firstIndex(where: { $0.id == item.id }) {
            local[i].position = Int64(max(0, seconds) * 10_000_000)
            if playbackDuration > 0 && seconds / playbackDuration > 0.95 { local[i].watched = true }
            if Int(seconds) % 10 == 0 { save() }
        }
    }

    private func reportProgress() {
        guard let item = playingItem, let stream else { return }
        let seconds = playbackTime
        let paused = playbackPhase != .playing
        Task { await emby.report("TimeUpdate", item: item, stream: stream, seconds: seconds, paused: paused) }
    }

    func togglePlayback() {
        guard let player, playbackPhase != .failed else { return }
        if playbackPhase == .playing || playbackPhase == .loading {
            player.pause()
            playbackPhase = .paused
        } else {
            if playbackPhase == .ended {
                playbackPhase = .loading
                player.seek(to: .zero)
            } else {
                playbackPhase = .loading
            }
            player.play()
        }
        reportProgress()
    }

    func seek(to seconds: Double) {
        guard let player, playbackDuration > 0 else { return }
        let target = min(playbackDuration, max(0, seconds))
        playbackTime = target
        if playbackPhase == .ended { playbackPhase = .paused }
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        reportProgress()
    }

    func setVolume(_ value: Double) {
        volume = min(1, max(0, value))
        UserDefaults.standard.set(volume, forKey: "playerVolume")
        player?.volume = Float(volume)
        if volume > 0 && muted { setMuted(false) }
    }

    func setMuted(_ value: Bool) {
        muted = value
        player?.isMuted = value
    }

    func stop() {
        generation = UUID()
        itemObservation = nil
        rateObservation = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        failureObserver = nil
        recovering = false
        if let p = player {
            if let observer { p.removeTimeObserver(observer) }
            let seconds = p.currentTime().seconds
            if let item = playingItem, seconds.isFinite {
                if let s = stream {
                    Task { await emby.report("Stop", item: item, stream: s, seconds: seconds, paused: true) }
                } else if let i = local.firstIndex(where: { $0.id == item.id }) {
                    local[i].position = Int64(max(0, seconds) * 10_000_000)
                    if playbackDuration > 0 && seconds / playbackDuration > 0.95 { local[i].watched = true }
                    save()
                }
            }
            p.pause()
        }
        observer = nil
        player = nil
        playingItem = nil
        stream = nil
        playbackTime = 0
        playbackDuration = 0
        playbackError = nil
        playbackPhase = .loading
        audioGroup = nil
        subtitleGroup = nil
        audioTracks = []
        subtitleTracks = []
        audioSelection = nil
        subtitleSelection = nil
        canDisableSubtitles = false
    }
}
