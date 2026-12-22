import Foundation
import Security
import SwiftUI

struct RadarrRootFolder: Decodable, Identifiable, Hashable {
    let id: Int
    let path: String
    var title: String { path }
}

struct RadarrQualityProfile: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
}

struct RadarrMovieCandidate {
    let title: String
    let year: Int?
    let tmdbID: Int?
    let imdbID: String?
}

enum RadarrAddResult: Equatable {
    case added
    case alreadyPresent
}

enum RadarrError: LocalizedError {
    case invalidAddress
    case invalidCredentials
    case noMovieMatch
    case invalidConfiguration
    case requestFailed(Int)

    var errorDescription: String? {
        switch self {
        case .invalidAddress: return "Inserisci un indirizzo Radarr HTTP o HTTPS valido."
        case .invalidCredentials: return "Radarr non ha accettato la chiave API."
        case .noMovieMatch: return "Radarr non ha trovato una corrispondenza certa per questo film."
        case .invalidConfiguration: return "Seleziona una cartella e un profilo qualità nelle preferenze."
        case .requestFailed(let status): return "Radarr ha risposto con errore \(status)."
        }
    }
}

enum RadarrSecretStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.antocom.loona.radarr",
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

struct RadarrClient {
    let baseURL: URL
    let apiKey: String
    let session: URLSession

    init(address: String, apiKey: String, session: URLSession = .shared) throws {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil, url.user == nil, url.query == nil, url.fragment == nil else {
            throw RadarrError.invalidAddress
        }
        self.baseURL = url
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    private func endpoint(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw RadarrError.invalidAddress
        }
        let prefix = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let apiRoot = prefix.lowercased().hasSuffix("api/v3") ? "/\(prefix)" : "/\(prefix.isEmpty ? "" : prefix + "/")api/v3"
        parts.path = apiRoot + "/" + path
        parts.queryItems = query.isEmpty ? nil : query
        guard let url = parts.url else { throw RadarrError.invalidAddress }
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
        guard let http = response as? HTTPURLResponse else { throw RadarrError.requestFailed(0) }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 { throw RadarrError.invalidCredentials }
            throw RadarrError.requestFailed(http.statusCode)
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

    func addMovie(_ candidate: RadarrMovieCandidate, rootFolder: String, qualityProfileID: Int) async throws -> RadarrAddResult {
        guard !rootFolder.isEmpty, qualityProfileID > 0 else { throw RadarrError.invalidConfiguration }
        let term: String
        if let tmdbID = candidate.tmdbID, tmdbID > 0 {
            term = "tmdb:\(tmdbID)"
        } else if let imdbID = candidate.imdbID, imdbID.hasPrefix("tt") {
            term = "imdb:\(imdbID)"
        } else {
            throw RadarrError.noMovieMatch
        }
        let data = try await send("movie/lookup", query: [URLQueryItem(name: "term", value: term)])
        guard let results = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let match = results.first(where: { value in
                  if let id = candidate.tmdbID, (value["tmdbId"] as? Int) == id { return true }
                  if let id = candidate.imdbID, (value["imdbId"] as? String) == id { return true }
                  let sameTitle = (value["title"] as? String)?.compare(candidate.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                  let sameYear = candidate.year == nil || (value["year"] as? Int) == candidate.year
                  return sameTitle && sameYear
              }), let tmdbID = match["tmdbId"] as? Int else {
            throw RadarrError.noMovieMatch
        }
        let existingData = try await send("movie", query: [URLQueryItem(name: "tmdbId", value: String(tmdbID))])
        if let existing = try JSONSerialization.jsonObject(with: existingData) as? [[String: Any]], !existing.isEmpty {
            return .alreadyPresent
        }
        var payload = match
        payload["rootFolderPath"] = rootFolder
        payload["qualityProfileId"] = qualityProfileID
        payload["monitored"] = true
        payload["addOptions"] = ["searchForMovie": true]
        _ = try await send("movie", method: "POST", body: payload)
        return .added
    }
}

struct RadarrAddButton: View {
    let candidate: RadarrMovieCandidate
    @AppStorage("radarrBaseURL") private var address = ""
    @AppStorage("radarrRootFolder") private var rootFolder = ""
    @AppStorage("radarrQualityProfileID") private var profileRaw = ""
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
                    status = "Configura Radarr nelle Preferenze → Dati."
                    openLoonaPreferences()
                    return
                }
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let client = try RadarrClient(address: address, apiKey: RadarrSecretStore.load())
                        let result = try await client.addMovie(candidate, rootFolder: rootFolder,
                                                               qualityProfileID: Int(profileRaw) ?? 0)
                        status = result == .added ? "Film aggiunto a Radarr." : "Il film è già presente in Radarr."
                    } catch {
                        status = error.localizedDescription
                    }
                }
            } label: {
                Label(busy ? "Invio a Radarr…" : "Aggiungi a Radarr", systemImage: "plus.circle")
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy)
            if !status.isEmpty {
                Text(status).font(.caption).foregroundStyle(LoonaStyle.muted)
            }
        }
        .task { hasAPIKey = !RadarrSecretStore.load().isEmpty }
    }
}