import Foundation

@MainActor
final class SharedSettings {
    static let shared = SharedSettings()
    private weak var emby: EmbyService?
    private var publishTask: Task<Void, Never>?

    private let stringPrefs: [String: String] = [
        "radarr.address": "radarrBaseURL",
        "radarr.rootFolder": "radarrRootFolder",
        "radarr.qualityProfileId": "radarrQualityProfileID",
        "sonarr.address": "sonarrBaseURL",
        "sonarr.rootFolder": "sonarrRootFolder",
        "sonarr.qualityProfileId": "sonarrQualityProfileID",
        "tmdb.apiKey": "tmdbAPIKey",
        "navigationLayout": "navigationLayout",
        "subtitleColor": "subtitleColor",
        "subtitleFont": "subtitleFont",
        "videoLook": "videoLook"
    ]

    private let doublePrefs = ["subtitleSize", "subtitleBackground", "subtitlePosition", "seriesThemeVolume"]
    private let boolPrefs = ["subtitleOutline", "seriesThemeEnabled"]

    func attach(_ service: EmbyService) {
        emby = service
        Task { await self.refreshFromServer() }
    }

    func detach() {
        emby = nil
        publishTask?.cancel()
    }

    private func localSnapshot() -> [String: String] {
        let defaults = UserDefaults.standard
        var values: [String: String] = [:]
        for (remote, local) in stringPrefs {
            if let value = defaults.string(forKey: local), !value.isEmpty { values[remote] = value }
        }
        for key in doublePrefs {
            if let value = defaults.object(forKey: key) as? Double { values[key] = String(value) }
        }
        for key in boolPrefs {
            if let value = defaults.object(forKey: key) as? Bool { values[key] = value ? "true" : "false" }
        }
        let radarrKey = RadarrSecretStore.load()
        if !radarrKey.isEmpty { values["radarr.apiKey"] = radarrKey }
        let sonarrKey = SonarrSecretStore.load()
        if !sonarrKey.isEmpty { values["sonarr.apiKey"] = sonarrKey }
        return values
    }

    private func apply(_ remote: [String: String]) {
        let defaults = UserDefaults.standard
        for (remoteKey, local) in stringPrefs {
            if let value = remote[remoteKey], !value.isEmpty { defaults.set(value, forKey: local) }
        }
        for key in doublePrefs {
            if let raw = remote[key], let value = Double(raw) { defaults.set(value, forKey: key) }
        }
        for key in boolPrefs {
            if let raw = remote[key], let value = Bool(raw) { defaults.set(value, forKey: key) }
        }
        if let key = remote["radarr.apiKey"], !key.isEmpty { _ = RadarrSecretStore.save(key) }
        if let key = remote["sonarr.apiKey"], !key.isEmpty { _ = SonarrSecretStore.save(key) }
    }

    func refreshFromServer() async {
        guard let emby else { return }
        let remote = (try? await emby.sharedSettings()) ?? [:]
        if !remote.isEmpty { apply(remote) }
        let local = localSnapshot()
        var merged = remote
        for (key, value) in local { merged[key] = value }
        if merged != remote { try? await emby.saveSharedSettings(merged) }
    }

    func publish() {
        publishTask?.cancel()
        publishTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await self.flush()
        }
    }

    func flush() async {
        guard let emby else { return }
        let remote = (try? await emby.sharedSettings()) ?? [:]
        var merged = remote
        for (key, value) in localSnapshot() { merged[key] = value }
        if merged != remote { try? await emby.saveSharedSettings(merged) }
    }
}
