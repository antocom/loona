import SwiftUI
import AVKit
import UniformTypeIdentifiers

enum PlaybackPhase: Equatable {
    case loading, playing, paused, ended, failed
}

struct PlayerTrack: Identifiable {
    let id: Int
    let name: String
    var serverIndex: Int? = nil
    var textSubtitle = false
    var isDefault = false
    var language: String? = nil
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
    @Published private(set) var externalSubtitleName: String?
    @Published private var externalCues: [SubtitleCue] = []
    @Published private(set) var subtitleDelay = SubtitleTiming.clamp(UserDefaults.standard.integer(forKey: "subtitleDelayMs"))
    @Published private(set) var dialogueBoost = DialogueBoost.load()
    @Published private(set) var dialogueBoostApplied = false
    @Published private(set) var autoSubtitleSync = UserDefaults.standard.object(forKey: "autoSubtitleSync") as? Bool ?? true
    @Published private(set) var subtitleSyncBusy = false
    @Published var subtitleSyncStatus: String?
    @Published private(set) var playbackRate = UserDefaults.standard.object(forKey: "playbackRate") as? Double ?? 1.0
    @Published private(set) var fillScreen = UserDefaults.standard.bool(forKey: "playerFillScreen")
    @Published private(set) var autoSkip = UserDefaults.standard.object(forKey: "autoSkipChapters") as? Bool ?? true
    @Published private(set) var chapters: [MediaChapter] = []
    @Published var skipHint: String?
    @Published var remoteHandoff: HandoffState?
    @Published private(set) var handoffEnabled = UserDefaults.standard.object(forKey: "handoffEnabled") as? Bool ?? true
    @Published private(set) var videoLook = VideoLook.load()
    @Published var compareVideoLook = false
    private var lastHandoffPublish: Double = -100
    private var skippedChapters = Set<Int>()
    @Published private var nativeSubtitleEvents: [(time: Double, text: String)] = []
    private var subtitleOutput: SubtitleOutput?
    @Published var subtitleError: String?
    private var subtitleRequest = UUID()
    var playbackSourceID: String? { stream?.sourceID }
    var selectedAudioIndex: Int? { selectedServerAudio }
    var selectedSubtitleIndex: Int? { selectedServerSubtitle }
    var hasSubtitleOverlay: Bool {
        !externalCues.isEmpty || (subtitleGroup != nil && subtitleSelection != nil)
    }

    func subtitleText(at videoTime: Double) -> String? {
        let time = SubtitleTiming.sourceTime(videoTime: videoTime, delay: subtitleDelay)
        if !externalCues.isEmpty {
            return SubtitleTiming.cue(at: time, in: externalCues)?.text
        }
        guard subtitleSelection != nil, let event = nativeSubtitleEvents.last(where: { $0.time <= time }),
              !event.text.isEmpty else { return nil }
        return event.text
    }
    let emby = EmbyService()
    private var stream: EmbyService.Stream?
    private var selectedServerAudio: Int?
    private var selectedServerSubtitle: Int?
    private var defaultAudioIndex: Int?
    private var observer: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var recovering = false
    private var retrying = false
    private var heartbeatTimer: Timer?
    private var pendingResume: Double?
    private var audioGroup: AVMediaSelectionGroup?
    private var serverAudioOptions: [Int: AVMediaSelectionOption] = [:]
    private var subtitleGroup: AVMediaSelectionGroup?
    private var itemObservation: NSKeyValueObservation?
    private var rateObservation: NSKeyValueObservation?
    private var lastReport: Double = -10
    private var lastLocalSave: Double = -10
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

    func importFiles(_ urls: [URL]) {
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

    private var didRestoreSession = false

    func restoreSession() async {
        guard !didRestoreSession else { return }
        didRestoreSession = true
        guard let session = SessionStore.load() else { return }
        emby.restore(session)
        SharedSettings.shared.attach(emby)
        connected = true
        await refresh()
        await pollHandoff()
    }

    func connect(address: String, username: String, password: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await emby.login(address: address, username: username, password: password)
            SharedSettings.shared.attach(emby)
            if let session = emby.rememberedSession, !SessionStore.save(session) {
                notice = "Impossibile ricordare la sessione su questo dispositivo."
            }
            connected = true
            do { remote = try await emby.items() }
            catch ClientError.sessionExpired {
                SessionStore.clear()
                emby.disconnect()
                connected = false
                self.error = ClientError.sessionExpired.localizedDescription
                return false
            } catch {
                notice = "Server temporaneamente non disponibile. Riprova ad aggiornare."
            }
            await pollHandoff()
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
        do { remote = try await emby.items() }
        catch ClientError.sessionExpired {
            SessionStore.clear()
            SharedSettings.shared.detach()
            emby.disconnect()
            connected = false
            remote = []
            self.error = ClientError.sessionExpired.localizedDescription
        } catch { self.error = error.localizedDescription }
    }

    func disconnect() async {
        if playingItem?.isRemote == true { stop() }
        SharedSettings.shared.detach()
        await emby.logout()
        SessionStore.clear()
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

    @discardableResult
    func deleteRemote(_ item: MediaItem) async -> Bool {
        guard item.isRemote else { return false }
        busy = true
        defer { busy = false }
        do {
            try await emby.deleteItem(item)
            if playingItem?.id == item.id { stop() }
            let remaining = LibraryCatalog.removing(item, from: remote)
            let removedIDs = Set(remote.map(\.id)).subtracting(remaining.map(\.id))
            remote = remaining
            if let selected, removedIDs.contains(selected.id) { self.selected = nil }
            notice = "Eliminato dalla libreria: \(item.title)"
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func play(_ item: MediaItem, forceTranscode: Bool = false,
              audioIndex: Int? = nil, subtitleIndex: Int? = nil, sourceID: String? = nil,
              retry: Bool = false) async {
        guard !Task.isCancelled else { return }
        if !retry { retrying = false }
        stop()
        var chosenAudio = audioIndex
        var chosenSubtitle = subtitleIndex
        if item.isRemote, chosenAudio == nil || chosenSubtitle == nil,
           let key = SmartPlayback.seriesMemoryKey(
               seriesID: item.seriesID ?? (item.kind == "Series" ? item.id : nil),
               seriesName: item.seriesName ?? (item.kind == "Series" ? item.title : nil)),
           let options = try? await emby.trackOptions(item.id) {
            if chosenAudio == nil,
               let language = SmartPlayback.rememberedLanguage(seriesKey: key, field: "audio"),
               let match = options.audio.first(where: {
                   SmartPlayback.languageMatches(preferred: language, available: $0.language ?? "")
               }) {
                chosenAudio = match.serverIndex
            }
            if chosenSubtitle == nil,
               let language = SmartPlayback.rememberedLanguage(seriesKey: key, field: "subtitle") {
                if language == "__off" {
                    chosenSubtitle = -1
                } else if let match = options.subtitles.first(where: {
                    $0.textSubtitle && SmartPlayback.languageMatches(preferred: language, available: $0.language ?? "")
                }) {
                    chosenSubtitle = match.serverIndex
                }
            }
        }
        selectedServerAudio = chosenAudio
        selectedServerSubtitle = chosenSubtitle
        let current = UUID()
        generation = current
        playbackAttempt = current
        playingItem = item
        remoteHandoff = nil
        lastHandoffPublish = -100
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
            } else if let link = item.directURL {
                guard let url = DirectLink.parse(link) else {
                    throw ClientError.message("Il link non è un indirizzo HTTP o HTTPS valido.")
                }
                asset = AVURLAsset(url: url)
            } else {
                let result = try await emby.stream(item, forceTranscode: forceTranscode,
                                                   audioIndex: chosenAudio, subtitleIndex: chosenSubtitle, sourceID: sourceID)
                remoteStream = result
                asset = result.asset
            }
            guard generation == current, !Task.isCancelled else { return }
            stream = remoteStream
            heartbeatTimer?.invalidate()
            heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.playingItem != nil, self.stream != nil else { return }
                    if self.playbackPhase == .paused { self.reportProgress() }
                }
            }
            let playerItem = AVPlayerItem(asset: asset)
            playerItem.audioTimePitchAlgorithm = .timeDomain
            if item.isRemote || item.directURL != nil { playerItem.preferredForwardBufferDuration = 15 }
            playerItem.preferredPeakBitRate = 0
            playerItem.preferredMaximumResolution = .zero
            let output = SubtitleOutput { [weak self] time, text in
                guard let self, self.generation == current else { return }
                self.nativeSubtitleEvents.removeAll { $0.time == time }
                self.nativeSubtitleEvents.append((time, text))
                self.nativeSubtitleEvents.sort { $0.time < $1.time }
            }
            subtitleOutput = output
            playerItem.add(output.output)
            let next = AVPlayer(playerItem: playerItem)
            next.automaticallyWaitsToMinimizeStalling = true
            next.allowsExternalPlayback = true
            next.volume = Float(volume)
            next.isMuted = muted
            player = next
            applyDialogueBoost(asset: asset, item: playerItem, generation: current)
            Task { await loadTracks(asset: asset, item: playerItem, generation: current) }
            lastReport = -10
            lastLocalSave = -10
            playbackDuration = Double(item.ticks ?? 0) / 10_000_000
            chapters = []
            skippedChapters = []
            if item.isRemote, let ticks = item.ticks, ticks > 0 {
                let runtime = Double(ticks) / 10_000_000
                Task {
                    if let list = try? await emby.chapters(itemID: item.id, duration: runtime),
                       !list.isEmpty, generation == current {
                        chapters = list
                    }
                }
            }
            if let ticks = item.position, ticks > 0, !item.watched {
                let resume = Double(ticks) / 10_000_000
                let target = SmartPlayback.resumeTarget(resume, cues: []).seconds
                pendingResume = target > 0 ? target : resume
            }

            itemObservation = playerItem.observe(\.status, options: [.initial, .new]) { [weak self] observed, _ in
                let failed = observed.status == .failed
                let ready = observed.status == .readyToPlay
                let message = observed.error?.localizedDescription
                Task { @MainActor in
                    guard let self, self.generation == current else { return }
                    if failed {
                        self.handleFailure(message ?? "Il Mac non riesce a riprodurre questo formato.", generation: current)
                    } else if ready, let position = self.pendingResume {
                        self.pendingResume = nil
                        self.player?.seek(to: CMTime(seconds: position, preferredTimescale: 600))
                    }
                }
            }
            rateObservation = next.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
                let status = observed.timeControlStatus
                Task { @MainActor in
                    guard let self, self.generation == current,
                          self.playbackPhase != .failed, self.playbackPhase != .ended else { return }
                    switch status {
                    case .playing:
                        self.playbackPhase = .playing
                        self.retrying = false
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
                let position = pendingResume ?? 0
                Task { await emby.report("Start", item: item, stream: remoteStream, seconds: position, paused: false) }
            }
            next.playImmediately(atRate: Float(playbackRate))
        } catch {
            guard generation == current, !Task.isCancelled else { return }
            playbackError = error.localizedDescription
            playbackPhase = .failed
        }
    }

    private func handleFailure(_ message: String, generation current: UUID) {
        guard generation == current, !recovering, !retrying else { return }
        if var item = playingItem, item.isRemote, stream != nil {
            if playbackTime > 0 {
                item.position = Int64(playbackTime * 10_000_000)
                item.watched = false
            }
            recovering = true
            retrying = true
            playbackPhase = .loading
            Task {
                guard generation == current else { return }
                await play(item, forceTranscode: true, audioIndex: selectedServerAudio,
                           subtitleIndex: selectedServerSubtitle, retry: true)
            }
        } else {
            playbackError = message
            playbackPhase = .failed
            player?.pause()
        }
    }

    private func loadTracks(asset: AVAsset, item: AVPlayerItem, generation current: UUID) async {
        if let tracks = stream?.tracks, !tracks.isEmpty {
            func entries(_ type: String) -> [PlayerTrack] {
                tracks.filter { $0.type == type }.compactMap { track in
                    guard let index = track.Index else { return nil }
                    let name = track.name.isEmpty ? "\(type) \(index + 1)" : track.name
                    return PlayerTrack(id: index, name: name, serverIndex: index, textSubtitle: track.isText,
                                   language: track.Language)
                }
            }
            audioTracks = entries("Audio")
            subtitleTracks = entries("Subtitle")
            defaultAudioIndex = tracks.first { $0.type == "Audio" && $0.IsDefault == true }?.Index
            audioSelection = selectedServerAudio ?? tracks.first { $0.type == "Audio" && $0.IsDefault == true }?.Index
            subtitleSelection = selectedServerSubtitle == -1 ? nil : selectedServerSubtitle
            selectedServerAudio = audioSelection
            selectedServerSubtitle = selectedServerSubtitle ?? -1
            canDisableSubtitles = true
            if stream?.method == "DirectPlay",
               let group = try? await asset.loadMediaSelectionGroup(for: .audible),
               generation == current {
                let server = tracks.filter { $0.type == "Audio" }.compactMap { track -> (Int, String?)? in
                    guard let index = track.Index else { return nil }
                    return (index, track.Language)
                }
                // Same number of tracks: keep their file order if languages cannot be matched.
                let byLanguage = AudioTrackMatching.mapping(server: server, options: group.options.map(\.extendedLanguageTag))
                let byOrder = server.count == group.options.count
                    ? Dictionary(uniqueKeysWithValues: zip(server.map(\.0), group.options.indices)) : nil
                if let mapping = byLanguage ?? byOrder {
                    audioGroup = group
                    serverAudioOptions = mapping.mapValues { group.options[$0] }
                    if let option = audioGroup.flatMap({ item.currentMediaSelection.selectedMediaOption(in: $0) }),
                       let index = serverAudioOptions.first(where: { $0.value == option })?.key {
                        audioSelection = index
                        selectedServerAudio = index
                    }
                }
            }
            if let group = try? await asset.loadMediaSelectionGroup(for: .legible),
               generation == current, group.allowsEmptySelection {
                subtitleGroup = group
                item.select(nil, in: group)
            }
            return
        }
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

    private func restartWithTracks(audio: Int?, subtitle: Int?, preserveText: Bool = false) {
        guard var item = playingItem, item.isRemote else { return }
        if playbackTime > 0 {
            item.position = Int64(playbackTime * 10_000_000)
            item.watched = false
        }
        let wasPaused = playbackPhase == .paused
        let sourceID = playbackSourceID
        let cues = externalCues, name = externalSubtitleName, selection = subtitleSelection
        // Selecting the default audio again needs no server-side stream change.
        let chosenAudio = (audio != nil && audio == defaultAudioIndex) ? nil : audio
        let chosenSubtitle = (subtitle == nil || subtitle == -1) ? nil : subtitle
        Task {
            await play(item, audioIndex: chosenAudio, subtitleIndex: chosenSubtitle, sourceID: sourceID)
            if preserveText && !cues.isEmpty {
                externalCues = cues
                externalSubtitleName = name
                subtitleSelection = selection
            }
            if wasPaused { player?.pause(); playbackPhase = .paused }
        }
    }

    func useDownloadedSubtitle(_ subtitle: RemoteSubtitle) async throws {
        guard let item = playingItem, item.isRemote, let sourceID = playbackSourceID else {
            throw ClientError.message("Il video non è collegato a Emby.")
        }
        let current = generation
        let data = try await emby.downloadSubtitle(itemID: item.id, sourceID: sourceID, subtitle: subtitle)
        let cues = WebVTT.cues(from: data)
        guard !cues.isEmpty else { throw ClientError.message("Il formato del sottotitolo non è leggibile.") }
        guard generation == current else { return }
        if let group = subtitleGroup, group.allowsEmptySelection {
            player?.currentItem?.select(nil, in: group)
        }
        subtitleSelection = nil
        externalCues = cues
        externalSubtitleName = subtitle.title
        if autoSubtitleSync, subtitleDelay == 0 { alignSubtitles(automatic: true) }
        let audioChange = selectedServerAudio != nil && selectedServerAudio != defaultAudioIndex
        if audioChange || (selectedServerSubtitle != nil && selectedServerSubtitle != -1) {
            restartWithTracks(audio: selectedServerAudio, subtitle: -1, preserveText: true)
        }
    }

    func selectAudio(_ index: Int) {
        if let id = playingItem?.id {
            UserDefaults.standard.set(index, forKey: "audioTrack:\(id)")
        }
        if let language = audioTracks.first(where: { $0.id == index })?.language {
            rememberTrack(field: "audio", language: language)
        }
        if let group = audioGroup, let option = serverAudioOptions[index],
           let item = player?.currentItem {
            item.select(option, in: group)
            audioSelection = index
            selectedServerAudio = index
            return
        }
        if let track = audioTracks.first(where: { $0.id == index }), let serverIndex = track.serverIndex {
            restartWithTracks(audio: serverIndex, subtitle: selectedServerSubtitle, preserveText: true)
            return
        }
        guard let group = audioGroup, group.options.indices.contains(index) else { return }
        player?.currentItem?.select(group.options[index], in: group)
        audioSelection = index
    }

    func selectSubtitle(_ index: Int?) {
        if let id = playingItem?.id {
            UserDefaults.standard.set(index ?? -1, forKey: "subtitleTrack:\(id)")
        }
        if let index, let language = subtitleTracks.first(where: { $0.id == index })?.language {
            rememberTrack(field: "subtitle", language: language)
        } else if index == nil {
            rememberTrack(field: "subtitle", language: "__off")
        }
        subtitleRequest = UUID()
        subtitleError = nil
        externalCues = []
        nativeSubtitleEvents = []
        externalSubtitleName = nil
        if let index, let track = subtitleTracks.first(where: { $0.id == index }), let serverIndex = track.serverIndex {
            if track.textSubtitle, let item = playingItem, let source = playbackSourceID {
                let request = subtitleRequest, current = generation
                Task {
                    do {
                        let data = try await emby.subtitleData(itemID: item.id, sourceID: source, index: serverIndex)
                        let cues = WebVTT.cues(from: data)
                        guard !cues.isEmpty else { throw ClientError.message("Sottotitolo vuoto o non leggibile.") }
                        guard generation == current, subtitleRequest == request else { return }
                        externalCues = cues
                        subtitleSelection = index
                        if autoSubtitleSync, subtitleDelay == 0 { alignSubtitles(automatic: true) }
                        let audioChange = selectedServerAudio != nil && selectedServerAudio != defaultAudioIndex
                        if audioChange || (selectedServerSubtitle != nil && selectedServerSubtitle != -1) {
                            restartWithTracks(audio: selectedServerAudio, subtitle: -1, preserveText: true)
                        }
                    } catch {
                        guard generation == current, subtitleRequest == request else { return }
                        subtitleError = error.localizedDescription
                    }
                }
            } else {
                restartWithTracks(audio: selectedServerAudio, subtitle: serverIndex)
            }
            return
        }
        if index == nil && subtitleTracks.contains(where: { $0.serverIndex != nil }) {
            subtitleSelection = nil
            if selectedServerSubtitle != -1 {
                restartWithTracks(audio: selectedServerAudio, subtitle: -1)
            }
            return
        }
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

    func setSubtitleDelay(_ value: Int) {
        subtitleDelay = SubtitleTiming.clamp(value)
        UserDefaults.standard.set(subtitleDelay, forKey: "subtitleDelayMs")
    }

    func setDialogueBoost(_ level: DialogueBoost) {
        dialogueBoost = level
        UserDefaults.standard.set(level.rawValue, forKey: "dialogueBoost")
        dialogueBoostApplied = false
        guard let item = player?.currentItem else { return }
        if level == .off {
            item.audioMix = nil
            return
        }
        let asset = item.asset
        let current = generation
        Task {
            let mix = await DialogueBoostAudio.audioMix(for: asset, level: level)
            guard generation == current, player?.currentItem === item else { return }
            item.audioMix = mix
            dialogueBoostApplied = mix != nil
        }
    }

    var dialogueBoostDescription: String {
        guard dialogueBoost != .off else { return "Originale" }
        return dialogueBoostApplied
            ? "\(dialogueBoost.name): voce più chiara"
            : "\(dialogueBoost.name) non disponibile per questo flusso"
    }

    private func applyDialogueBoost(asset: AVAsset, item: AVPlayerItem, generation current: UUID) {
        dialogueBoostApplied = false
        let level = dialogueBoost
        guard level != .off else {
            item.audioMix = nil
            return
        }
        Task {
            let mix = await DialogueBoostAudio.audioMix(for: asset, level: level)
            guard generation == current, player?.currentItem === item else { return }
            item.audioMix = mix
            dialogueBoostApplied = mix != nil
        }
    }

    func setAutoSubtitleSync(_ value: Bool) {
        autoSubtitleSync = value
        UserDefaults.standard.set(value, forKey: "autoSubtitleSync")
    }

    private func flashHint(_ text: String, seconds: Double = 2) {
        skipHint = text
        Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if skipHint == text { skipHint = nil }
        }
    }

    /// Compares the subtitle cue starts with the speech found in the audio and
    /// sets the delay that lines them up. With [automatic] it runs silently
    /// and only for local files, where reading the audio costs no bandwidth.
    func alignSubtitles(automatic: Bool = false) {
        guard !subtitleSyncBusy else { return }
        guard let item = playingItem, !externalCues.isEmpty,
              let asset = player?.currentItem?.asset else {
            if !automatic {
                subtitleSyncStatus = "Serve un sottotitolo di testo. Scegli una traccia di testo o scaricane uno."
            }
            return
        }
        if automatic && item.filePath == nil { return }
        let starts = externalCues.map(\.start)
        let current = generation
        subtitleSyncBusy = true
        subtitleSyncStatus = automatic ? nil : "Analisi dell'audio in corso…"
        Task {
            defer { if generation == current { subtitleSyncBusy = false } }
            do {
                let speech = try await SubtitleSync.speechFrames(for: asset)
                guard generation == current else { return }
                guard let result = SubtitleSync.offset(cueStarts: starts, speech: speech) else {
                    if !automatic {
                        subtitleSyncStatus = "Lo scarto non è misurabile. Regola i sottotitoli a mano."
                    }
                    return
                }
                let milliseconds = Int((result.offset * 1000).rounded())
                if abs(milliseconds) < 20 {
                    subtitleSyncStatus = "I sottotitoli sono già allineati."
                    if !automatic { flashHint("Sottotitoli già allineati") }
                } else {
                    setSubtitleDelay(milliseconds)
                    let text = String(format: "%+d ms", subtitleDelay)
                    subtitleSyncStatus = "Sottotitoli spostati di \(text)."
                    flashHint("Sottotitoli allineati: \(text)")
                }
            } catch {
                guard generation == current else { return }
                subtitleSyncStatus = automatic ? nil : error.localizedDescription
            }
        }
    }

    private func rememberTrack(field: String, language: String?) {
        let key = SmartPlayback.seriesMemoryKey(
            seriesID: playingItem?.seriesID ?? (playingItem?.kind == "Series" ? playingItem?.id : nil),
            seriesName: playingItem?.seriesName ?? (playingItem?.kind == "Series" ? playingItem?.title : nil))
        SmartPlayback.rememberLanguage(seriesKey: key, field: field, language: language)
    }

    func setPlaybackRate(_ value: Double) {
        playbackRate = min(2, max(0.5, value))
        UserDefaults.standard.set(playbackRate, forKey: "playbackRate")
        if playbackPhase == .playing { player?.rate = Float(playbackRate) }
    }

    func setFillScreen(_ value: Bool) {
        fillScreen = value
        UserDefaults.standard.set(value, forKey: "playerFillScreen")
    }

    func setAutoSkip(_ value: Bool) {
        autoSkip = value
        UserDefaults.standard.set(value, forKey: "autoSkipChapters")
    }


    func setHandoffEnabled(_ value: Bool) {
        handoffEnabled = value
        UserDefaults.standard.set(value, forKey: "handoffEnabled")
        if value { publishHandoff() }
    }

    func setVideoLook(_ id: String) {
        videoLook = VideoLook.lookup(id)
        compareVideoLook = false
        UserDefaults.standard.set(videoLook.id, forKey: "videoLook")
        SharedSettings.shared.publish()
    }

    private func handoffSnapshot(playing: Bool, at seconds: Double) -> HandoffState? {
        guard handoffEnabled, connected, let item = playingItem, item.isRemote,
              !item.id.isEmpty, seconds > 0 else { return nil }
        let total = playbackDuration > 0 ? playbackDuration : Double(item.ticks ?? 0) / 10_000_000
        var subtitle = ""
        if item.kind == "Episode" {
            let season = item.parentIndex.map { String(format: "S%02d", $0) }
            let episode = item.index.map { String(format: "E%02d", $0) }
            subtitle = [item.seriesName, [season, episode].compactMap { $0 }.joined(separator: " ")]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        } else if let year = item.year {
            subtitle = String(year)
        }
        return HandoffState(itemID: item.id, title: item.title, subtitle: subtitle,
                            position: seconds, duration: total,
                            deviceID: HandoffIdentity.deviceID, deviceName: HandoffIdentity.deviceName,
                            updatedAt: Date(), playing: playing)
    }

    func publishHandoff(playing: Bool? = nil, at seconds: Double? = nil) {
        let state = handoffSnapshot(playing: playing ?? (playbackPhase == .playing), at: seconds ?? playbackTime)
        guard let state else { return }
        Task { try? await emby.saveHandoff(state.prefs) }
    }

    func pollHandoff() async {
        guard connected, !busy else { return }
        guard let prefs = try? await emby.handoff() else { return }
        let state = HandoffState.from(prefs: prefs)
        let active = state.flatMap { $0.isActive(currentDeviceID: HandoffIdentity.deviceID) ? $0 : nil }
        if remoteHandoff != active { remoteHandoff = active }
    }

    func skipChapter(_ action: ChapterAction) {
        skippedChapters.insert(action.chapter.id)
        seek(to: action.target)
        skipHint = action.label
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if skipHint == action.label { skipHint = nil }
        }
    }

    var sourceDescription: String {
        switch stream?.method {
        case "DirectPlay": return "File originale dal server, nessuna conversione."
        case "DirectStream": return "Il server rimuxa il file senza ricodificare il video."
        case "Transcode": return "Il server converte il video in H.264 per questo Mac."
        default:
            if playingItem?.directURL != nil { return "Link diretto." }
            return playbackSourceID == nil ? "File locale." : "Origine non ancora disponibile."
        }
    }

    var resolutionDescription: String {
        if let size = player?.currentItem?.presentationSize, size.width > 0, size.height > 0 {
            return "\(Int(size.width))×\(Int(size.height))"
        }
        return "Non ancora noto"
    }

    private func tick(_ seconds: Double) {
        guard seconds.isFinite, let player else { return }
        playbackTime = max(0, seconds)
        let duration = player.currentItem?.duration.seconds ?? 0
        if duration.isFinite && duration > 0 { playbackDuration = duration }
        if autoSkip, !chapters.isEmpty,
           let action = SmartPlayback.chapterAction(at: playbackTime, chapters: chapters, autoSkip: autoSkip),
           action.canAutoSkip, action.target > playbackTime, !skippedChapters.contains(action.chapter.id) {
            skipChapter(action)
        }
        if stream != nil && (seconds - lastReport >= 10 || seconds < lastReport) {
            lastReport = seconds
            reportProgress()
        } else if stream == nil, let item = playingItem,
                  let i = local.firstIndex(where: { $0.id == item.id }) {
            local[i].position = Int64(max(0, seconds) * 10_000_000)
            if playbackDuration > 0 && seconds / playbackDuration > 0.95 { local[i].watched = true }
            if seconds - lastLocalSave >= 10 || seconds < lastLocalSave {
                lastLocalSave = seconds
                save()
            }
        }
        if playbackTime > 0 && (playbackTime - lastHandoffPublish >= 15 || playbackTime < lastHandoffPublish) {
            lastHandoffPublish = playbackTime
            publishHandoff()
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
            player.playImmediately(atRate: Float(playbackRate))
            let startTime = playbackTime
            let current = generation
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard let self, self.generation == current else { return }
                guard self.playbackPhase != .paused, self.playbackPhase != .ended else { return }
                if self.playbackTime <= startTime + 0.2 {
                    self.handleFailure("Ripresa dopo la pausa non riuscita.", generation: current)
                }
            }
        }
        reportProgress()
        publishHandoff(playing: playbackPhase == .playing)
    }

    func seek(to seconds: Double) {
        guard let player, playbackDuration > 0 else { return }
        let target = min(playbackDuration, max(0, seconds))
        nativeSubtitleEvents = []
        playbackTime = target
        if playbackPhase == .ended { playbackPhase = .paused }
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        reportProgress()
        publishHandoff(playing: playbackPhase == .playing)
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
        subtitleOutput = nil
        nativeSubtitleEvents = []
        externalCues = []
        externalSubtitleName = nil
        subtitleRequest = UUID()
        subtitleError = nil
        itemObservation = nil
        rateObservation = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        failureObserver = nil
        recovering = false
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        pendingResume = nil
        dialogueBoostApplied = false
        subtitleSyncBusy = false
        subtitleSyncStatus = nil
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
        if playbackTime > 0, playingItem?.isRemote == true {
            publishHandoff(playing: false, at: playbackTime)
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
        serverAudioOptions = [:]
        subtitleGroup = nil
        defaultAudioIndex = nil
        audioTracks = []
        subtitleTracks = []
        audioSelection = nil
        subtitleSelection = nil
        canDisableSubtitles = false
        chapters = []
        skippedChapters = []
        skipHint = nil
    }
}

// Receive timed text ahead of presentation so the overlay follows the video clock.
private final class SubtitleOutput: NSObject, AVPlayerItemLegibleOutputPushDelegate, @unchecked Sendable {
    let output = AVPlayerItemLegibleOutput()
    private let receive: @MainActor (Double, String) -> Void

    init(receive: @escaping @MainActor (Double, String) -> Void) {
        self.receive = receive
        super.init()
        output.suppressesPlayerRendering = true
        output.advanceIntervalForDelegateInvocation = 10
        output.setDelegate(self, queue: .main)
    }

    func legibleOutput(_ output: AVPlayerItemLegibleOutput, didOutputAttributedStrings strings: [NSAttributedString],
                       nativeSampleBuffers nativeSamples: [Any], forItemTime itemTime: CMTime) {
        let time = itemTime.seconds
        let text = strings.map(\.string).joined(separator: "\n")
        guard time.isFinite else { return }
        MainActor.assumeIsolated { receive(time, text) }
    }
}
