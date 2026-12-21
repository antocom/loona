import SwiftUI
import AVKit
import UniformTypeIdentifiers

@MainActor
final class AppStore: ObservableObject {
    @Published var local: [MediaItem] = []
    @Published var remote: [MediaItem] = []
    @Published var connected = false
    @Published var busy = false
    @Published var error: String?
    @Published var selected: MediaItem?
    @Published var player: AVPlayer?
    @Published var playingItem: MediaItem?
    let emby = EmbyService()
    private var stream: EmbyService.Stream?
    private var observer: Any?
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
            selected = nil
        } catch { self.error = error.localizedDescription }
    }

    func toggleWatched(_ item: MediaItem) async {
        let watched = !item.watched
        do {
            if item.isRemote {
                try await emby.setWatched(item, watched: watched)
                if let i = remote.firstIndex(where: { $0.id == item.id }) { remote[i].watched = watched }
                selected = remote.first { $0.id == item.id }
            } else {
                if let i = local.firstIndex(where: { $0.id == item.id }) {
                    local[i].watched = watched
                    if !watched { local[i].position = nil }
                }
                save()
                selected = local.first { $0.id == item.id }
            }
        } catch { self.error = error.localizedDescription }
    }

    func play(_ item: MediaItem) async {
        stop()
        let current = UUID()
        generation = current
        busy = true
        defer { busy = false }
        do {
            let asset: AVAsset
            var remoteStream: EmbyService.Stream?
            if let path = item.filePath {
                guard FileManager.default.fileExists(atPath: path) else {
                    throw ClientError.message("Il file non è più disponibile: " + path)
                }
                asset = AVURLAsset(url: URL(fileURLWithPath: path))
            } else {
                let result = try await emby.stream(item)
                remoteStream = result
                asset = result.asset
            }
            guard generation == current else { return }
            stream = remoteStream
            playingItem = item
            let newPlayer = AVPlayer(playerItem: AVPlayerItem(asset: asset))
            player = newPlayer
            lastReport = -10
            if let ticks = item.position, ticks > 0, !item.watched {
                await newPlayer.seek(to: CMTime(seconds: Double(ticks) / 10_000_000, preferredTimescale: 600))
            }
            if let s = remoteStream { await emby.report("Start", item: item, stream: s, seconds: newPlayer.currentTime().seconds.isFinite ? newPlayer.currentTime().seconds : 0, paused: false) }
            guard generation == current else { return }
            observer = newPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] time in
                Task { @MainActor in self?.tick(time.seconds) }
            }
            newPlayer.play()
        } catch { self.error = error.localizedDescription }
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, let item = playingItem, let player else { return }
        let paused = player.rate == 0
        if let s = stream, seconds - lastReport >= 10 || seconds < lastReport {
            lastReport = seconds
            Task { await emby.report("TimeUpdate", item: item, stream: s, seconds: seconds, paused: paused) }
        } else if !item.isRemote, let i = local.firstIndex(where: { $0.id == item.id }) {
            local[i].position = Int64(max(0, seconds) * 10_000_000)
            let duration = player.currentItem?.duration.seconds ?? 0
            if duration.isFinite && duration > 0 && seconds / duration > 0.95 { local[i].watched = true }
            if Int(seconds) % 10 == 0 { save() }
        }
    }

    func stop() {
        generation = UUID()
        if let p = player {
            if let observer { p.removeTimeObserver(observer) }
            let seconds = p.currentTime().seconds
            if let item = playingItem, seconds.isFinite {
                if let s = stream {
                    Task { await emby.report("Stop", item: item, stream: s, seconds: seconds, paused: true) }
                } else if let i = local.firstIndex(where: { $0.id == item.id }) {
                    local[i].position = Int64(max(0, seconds) * 10_000_000)
                    let duration = p.currentItem?.duration.seconds ?? 0
                    if duration.isFinite && duration > 0 && seconds / duration > 0.95 { local[i].watched = true }
                    save()
                }
            }
            p.pause()
        }
        observer = nil
        player = nil
        playingItem = nil
        stream = nil
    }
}
