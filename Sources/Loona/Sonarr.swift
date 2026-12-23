import Foundation
import Security
import SwiftUI

struct SonarrSeriesCandidate {
    let title: String
    let year: Int?
    let tvdbID: Int?
    let imdbID: String?
}

enum SonarrAddResult: Equatable {
    case added
    case alreadyPresent
}

enum SonarrError: LocalizedError {
    case invalidAddress
    case invalidCredentials
    case noSeriesMatch
    case invalidConfiguration
    case requestFailed(Int)

    var errorDescription: String? {
        switch self {
        case .invalidAddress: return "Inserisci un indirizzo Sonarr HTTP o HTTPS valido."
        case .invalidCredentials: return "Sonarr non ha accettato la chiave API."
        case .noSeriesMatch: return "Sonarr non ha trovato una corrispondenza certa per questa serie."
        case .invalidConfiguration: return "Seleziona una cartella e un profilo qualità nelle preferenze."
        case .requestFailed(let status): return "Sonarr ha risposto con errore \(status)."
        }
    }
}

enum SonarrSecretStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.antocom.loona.sonarr",
        kSecAttrAccount as String: "api-key"
    ]

    static func load() -> String {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func save(_ value: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        let update = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var entry = query
            entry[kSecValueData as String] = data
            return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}

struct SonarrClient {
    let baseURL: URL
    let apiKey: String
    let session: URLSession

    init(address: String, apiKey: String, session: URLSession = .shared) throws {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil, url.user == nil, url.query == nil, url.fragment == nil else {
            throw SonarrError.invalidAddress
        }
        baseURL = url
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    private func endpoint(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw SonarrError.invalidAddress
        }
        let prefix = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let apiRoot = prefix.lowercased().hasSuffix("api/v3") ? "/\(prefix)" : "/\(prefix.isEmpty ? "" : prefix + "/")api/v3"
        parts.path = apiRoot + "/" + path
        parts.queryItems = query.isEmpty ? nil : query
        guard let url = parts.url else { throw SonarrError.invalidAddress }
        return url
    }

    private func send(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: [String: Any]? = nil) async throws -> Data {
        var request = URLRequest(url: try endpoint(path, query: query))
        request.httpMethod = method
        request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SonarrError.requestFailed(0) }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 { throw SonarrError.invalidCredentials }
            throw SonarrError.requestFailed(http.statusCode)
        }
        return data
    }

    func testConnection() async throws -> (folders: [RadarrRootFolder], profiles: [RadarrQualityProfile]) {
        async let folderData = send("rootfolder")
        async let profileData = send("qualityprofile")
        let (folders, profiles) = try await (folderData, profileData)
        return (try JSONDecoder().decode([RadarrRootFolder].self, from: folders),
                try JSONDecoder().decode([RadarrQualityProfile].self, from: profiles))
    }

    func addSeries(_ candidate: SonarrSeriesCandidate, rootFolder: String, qualityProfileID: Int) async throws -> SonarrAddResult {
        guard !rootFolder.isEmpty, qualityProfileID > 0 else { throw SonarrError.invalidConfiguration }
        let term: String
        if let tvdbID = candidate.tvdbID, tvdbID > 0 {
            term = "tvdb:\(tvdbID)"
        } else if let imdbID = candidate.imdbID, imdbID.hasPrefix("tt") {
            term = "imdb:\(imdbID)"
        } else {
            throw SonarrError.noSeriesMatch
        }
        let data = try await send("series/lookup", query: [URLQueryItem(name: "term", value: term)])
        guard let results = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let match = results.first(where: { value in
                  if let id = candidate.tvdbID, (value["tvdbId"] as? Int) == id { return true }
                  if let id = candidate.imdbID, (value["imdbId"] as? String) == id { return true }
                  let sameTitle = (value["title"] as? String)?.compare(candidate.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                  let sameYear = candidate.year == nil || (value["year"] as? Int) == candidate.year
                  return sameTitle && sameYear
              }), let tvdbID = match["tvdbId"] as? Int, tvdbID > 0 else {
            throw SonarrError.noSeriesMatch
        }
        let existingData = try await send("series", query: [URLQueryItem(name: "tvdbId", value: String(tvdbID))])
        if let existing = try JSONSerialization.jsonObject(with: existingData) as? [[String: Any]], !existing.isEmpty {
            return .alreadyPresent
        }
        var payload = match
        payload["rootFolderPath"] = rootFolder
        payload["qualityProfileId"] = qualityProfileID
        payload["monitored"] = true
        payload["seasonFolder"] = true
        payload["addOptions"] = ["searchForMissingEpisodes": true]
        _ = try await send("series", method: "POST", body: payload)
        return .added
    }
}

struct SonarrAddButton: View {
    let candidate: SonarrSeriesCandidate
    @AppStorage("sonarrBaseURL") private var address = ""
    @AppStorage("sonarrRootFolder") private var rootFolder = ""
    @AppStorage("sonarrQualityProfileID") private var profileRaw = ""
    @State private var hasAPIKey = false
    @State private var busy = false
    @State private var status = ""

    private var configured: Bool {
        !address.isEmpty && hasAPIKey && !rootFolder.isEmpty && Int(profileRaw) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                guard configured else {
                    status = "Configura Sonarr nelle Preferenze → Dati."
                    openLoonaPreferences()
                    return
                }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let client = try SonarrClient(address: address, apiKey: SonarrSecretStore.load())
                        let result = try await client.addSeries(candidate, rootFolder: rootFolder,
                                                                qualityProfileID: Int(profileRaw) ?? 0)
                        status = result == .added ? "Serie aggiunta a Sonarr." : "La serie è già presente in Sonarr."
                    } catch {
                        status = error.localizedDescription
                    }
                }
            } label: {
                Label(busy ? "Invio a Sonarr…" : "Aggiungi a Sonarr", systemImage: "plus.circle")
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy)
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(LoonaStyle.muted) }
        }
        .task { hasAPIKey = !SonarrSecretStore.load().isEmpty }
    }
}

struct SonarrPreferences: View {
    @AppStorage("sonarrBaseURL") private var address = ""
    @AppStorage("sonarrRootFolder") private var rootFolder = ""
    @AppStorage("sonarrQualityProfileID") private var profileRaw = ""
    @State private var apiKey = ""
    @State private var folders: [RadarrRootFolder] = []
    @State private var profiles: [RadarrQualityProfile] = []
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Sonarr").font(.headline).foregroundStyle(LoonaStyle.text)
            Text("Collega Sonarr per aggiungere le serie suggerite che non sono nella libreria Emby.")
                .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
            TextField("Indirizzo Sonarr", text: $address).textFieldStyle(.roundedBorder)
            SecureField("Chiave API", text: $apiKey).textFieldStyle(.roundedBorder)
            HStack {
                Button(busy ? "Verifica…" : "Verifica e carica opzioni") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let client = try SonarrClient(address: address, apiKey: apiKey)
                            let options = try await client.testConnection()
                            guard SonarrSecretStore.save(apiKey) else {
                                status = "Impossibile salvare la chiave nel portachiavi."
                                return
                            }
                            folders = options.folders
                            profiles = options.profiles
                            SharedSettings.shared.publish()
                            if !folders.contains(where: { $0.path == rootFolder }), let first = folders.first { rootFolder = first.path }
                            if !profiles.contains(where: { String($0.id) == profileRaw }), let first = profiles.first { profileRaw = String(first.id) }
                            status = folders.isEmpty || profiles.isEmpty
                                ? "Sonarr è collegato, ma non ha cartelle o profili qualità disponibili."
                                : "Collegamento riuscito."
                        } catch { status = error.localizedDescription }
                    }
                }.disabled(busy || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if busy { ProgressView().controlSize(.small) }
            }
            if !folders.isEmpty {
                Picker("Cartella serie", selection: $rootFolder) {
                    ForEach(folders) { folder in Text(folder.path).tag(folder.path) }
                }
            }
            if !profiles.isEmpty {
                Picker("Profilo qualità", selection: $profileRaw) {
                    ForEach(profiles) { profile in Text(profile.name).tag(String(profile.id)) }
                }
            }
            if !status.isEmpty { Text(status).font(.caption).foregroundStyle(LoonaStyle.muted) }
        }
        .onChange(of: rootFolder) { _ in SharedSettings.shared.publish() }
        .onChange(of: profileRaw) { _ in SharedSettings.shared.publish() }
        .task {
            await SharedSettings.shared.refreshFromServer()
            apiKey = SonarrSecretStore.load()
            if !apiKey.isEmpty, let client = try? SonarrClient(address: address, apiKey: apiKey),
               let options = try? await client.testConnection() {
                folders = options.folders
                profiles = options.profiles
            }
        }
    }
}