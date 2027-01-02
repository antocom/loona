import Foundation

@MainActor
final class EmbyService {
    private(set) var base: URL?
    private(set) var userID = ""
    private var token = ""
    private let deviceID = UUID().uuidString
    var connected: Bool { base != nil && !token.isEmpty }

    private func endpoint(_ path: String, _ query: [URLQueryItem] = []) throws -> URL {
        guard let base, var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw ClientError.message("Server non collegato.")
        }
        parts.path = base.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty
            ? "/" + path : base.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).withLeadingSlash + "/" + path
        if !query.isEmpty { parts.queryItems = query }
        guard let url = parts.url else { throw ClientError.message("Indirizzo non valido.") }
        return url
    }

    private func request(_ url: URL, body: [String: Any]? = nil) throws -> URLRequest {
        var req = URLRequest(url: url)
        req.setValue("Emby Client=\"Loona\", Device=\"Mac\", DeviceId=\"\(deviceID)\", Version=\"0.9.6\"", forHTTPHeaderField: "X-Emby-Authorization")
        if !token.isEmpty { req.setValue(token, forHTTPHeaderField: "X-Emby-Token") }
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func send(_ url: URL, body: [String: Any]? = nil) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request(url, body: body))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { throw ClientError.sessionExpired }
            throw ClientError.message("Il server ha risposto con errore \(code).")
        }
        return data
    }

    func login(address: String, username: String, password: String) async throws {
        var value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.contains("://") { value = "https://" + value }
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host != nil,
              url.user == nil, url.query == nil, url.fragment == nil else {
            throw ClientError.message("Inserisci un indirizzo HTTP o HTTPS valido.")
        }
        disconnect()
        base = url
        do {
            let data = try await send(endpoint("Users/AuthenticateByName"), body: ["Username": username, "Pw": password])
            let result = try JSONDecoder().decode(LoginResult.self, from: data)
            token = result.AccessToken
            userID = result.User.Id
        } catch ClientError.sessionExpired {
            disconnect()
            throw ClientError.message("Nome utente o password non validi.")
        } catch { disconnect(); throw error }
    }

    var rememberedSession: RememberedSession? {
        guard let base, !token.isEmpty, !userID.isEmpty else { return nil }
        return RememberedSession(base: base, userID: userID, token: token)
    }

    func restore(_ session: RememberedSession) {
        base = session.base
        token = session.token
        userID = session.userID
    }

    func disconnect() { base = nil; token = ""; userID = "" }

    func items() async throws -> [MediaItem] {
        let pageSize = 200
        var result: [MediaItem] = []
        var seen = Set<String>()
        while true {
            let query = [
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Season,Episode,Video,MusicVideo"),
                URLQueryItem(name: "Fields", value: "Overview,SortName,ParentId,ProviderIds,CommunityRating,CriticRating,RunTimeTicks,DateCreated"),
                URLQueryItem(name: "SortBy", value: "SortName"),
                URLQueryItem(name: "EnableUserData", value: "true"),
                URLQueryItem(name: "EnableImages", value: "true"),
                URLQueryItem(name: "EnableImageTypes", value: "Primary,Backdrop,Logo"),
                URLQueryItem(name: "StartIndex", value: String(result.count)),
                URLQueryItem(name: "Limit", value: String(pageSize))
            ]
            let data = try await send(endpoint("Users/\(userID)/Items", query))
            let page = try JSONDecoder().decode(ItemList.self, from: data)
            let fresh = page.Items.map(\.item).filter { seen.insert($0.id).inserted }
            result.append(contentsOf: fresh)
            if fresh.isEmpty || page.Items.count < pageSize ||
                (page.TotalRecordCount.map { result.count >= $0 } ?? false) { break }
        }
        return result
    }

    func details(_ item: MediaItem) async throws -> EmbyItemDetails {
        let data = try await send(endpoint("Users/\(userID)/Items/\(item.id)", [
            URLQueryItem(name: "Fields", value: "People,ProviderIds,Overview")
        ]))
        return try JSONDecoder().decode(EmbyItemDetails.self, from: data)
    }

    func similar(_ item: MediaItem) async throws -> [MediaItem] {
        let data = try await send(endpoint("Items/\(item.id)/Similar", [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Limit", value: "12"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie"),
            URLQueryItem(name: "Fields", value: "Overview,ProviderIds")
        ]))
        return try JSONDecoder().decode(ItemList.self, from: data).Items.map(\.item)
    }

    func personFilmography(_ person: EmbyPerson) async throws -> [MediaItem] {
        guard let id = person.Id else { return [] }
        let data = try await send(endpoint("Users/\(userID)/Items", [
            URLQueryItem(name: "PersonIds", value: id),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
            URLQueryItem(name: "Fields", value: "Overview,ProviderIds"),
            URLQueryItem(name: "SortBy", value: "ProductionYear,SortName"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "Limit", value: "200")
        ]))
        return try JSONDecoder().decode(ItemList.self, from: data).Items.map(\.item)
    }

    func fromDirector(_ item: MediaItem, person: EmbyPerson) async throws -> [MediaItem] {
        guard let id = person.Id else { return [] }
        let data = try await send(endpoint("Users/\(userID)/Items", [
            URLQueryItem(name: "PersonIds", value: id),
            URLQueryItem(name: "PersonTypes", value: "Director"),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie"),
            URLQueryItem(name: "ExcludeItemIds", value: item.id),
            URLQueryItem(name: "Fields", value: "Overview,ProviderIds"),
            URLQueryItem(name: "Limit", value: "12")
        ]))
        return try JSONDecoder().decode(ItemList.self, from: data).Items.map(\.item).filter { $0.id != item.id }
    }

    func personImageData(_ id: String) async throws -> Data {
        try await send(endpoint("Items/\(id)/Images/Primary", [URLQueryItem(name: "maxWidth", value: "300")]))
    }

    func imageURL(_ item: MediaItem) -> URL? {
        try? endpoint("Items/\(item.id)/Images/Primary", [URLQueryItem(name: "maxWidth", value: "500")])
    }

    func imageData(_ item: MediaItem) async throws -> Data {
        guard let url = imageURL(item) else { throw ClientError.message("Immagine non disponibile.") }
        return try await send(url)
    }

    func backdropData(_ item: MediaItem) async throws -> Data {
        try await send(endpoint("Items/\(item.backdropItemID ?? item.id)/Images/Backdrop/0", [URLQueryItem(name: "maxWidth", value: "1920")]))
    }

    func logoData(_ item: MediaItem) async throws -> Data {
        try await send(endpoint("Items/\(item.logoItemID ?? item.id)/Images/Logo", [URLQueryItem(name: "maxWidth", value: "900")]))
    }

    func seriesThemeData(_ seriesID: String) async throws -> Data? {
        struct ThemeSongs: Decodable {
            struct Song: Decodable { let Id: String }
            let Items: [Song]
        }
        let data = try await send(endpoint("Items/\(seriesID)/ThemeSongs", [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Limit", value: "1")
        ]))
        let songs = try JSONDecoder().decode(ThemeSongs.self, from: data)
        guard let song = songs.Items.first else { return nil }
        return try await send(endpoint("Audio/\(song.Id)/stream", [
            URLQueryItem(name: "Static", value: "true"),
            URLQueryItem(name: "MediaSourceId", value: "mediasource_\(song.Id)")
        ]))
    }

    struct Stream {
        let asset: AVAsset
        let sourceID: String
        let sessionID: String?
        let method: String
        let tracks: [EmbyMediaTrack]
    }

    struct TrackOptions {
        let audio: [PlayerTrack]
        let subtitles: [PlayerTrack]
        let defaultAudio: Int?
    }

    // Read audio and subtitle tracks before playback, without opening a session.
    func trackOptions(_ itemID: String) async throws -> TrackOptions {
        let data = try await send(endpoint("Items/\\(itemID)/PlaybackInfo", [URLQueryItem(name: "UserId", value: userID)]),
                                  body: ["UserId": userID, "IsPlayback": false])
        let info = try JSONDecoder().decode(PlaybackInfo.self, from: data)
        let sources = info.MediaSources ?? []
        let source = sources.first(where: { $0.SupportsDirectPlay == true })
            ?? sources.first(where: { $0.SupportsDirectStream == true }) ?? sources.first
        let streams = source?.MediaStreams ?? []
        func entries(_ type: String) -> [PlayerTrack] {
            streams.filter { $0.type == type }.compactMap { track in
                guard let index = track.Index else { return nil }
                return PlayerTrack(id: index, name: track.name, serverIndex: index,
                                   textSubtitle: track.isText, isDefault: track.IsDefault == true,
                                   language: track.Language)
            }
        }
        let audio = entries("Audio")
        return TrackOptions(audio: audio, subtitles: entries("Subtitle"),
                            defaultAudio: audio.first(where: { $0.isDefault })?.id ?? audio.first?.id)
    }

    func chapters(itemID: String, duration: Double) async throws -> [MediaChapter] {
        let data = try await send(endpoint("Users/\(userID)/Items/\(itemID)", [
            URLQueryItem(name: "Fields", value: "Chapters")
        ]))
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = root["Chapters"] as? [[String: Any]] else { return [] }
        return SmartPlayback.parseChapters(raw, duration: duration)
    }

    private func playbackURL(_ value: String) throws -> URL {
        guard let base else { throw ClientError.message("Server non collegato.") }
        let directory = base.absoluteString.hasSuffix("/") ? base : base.appendingPathComponent("")
        guard let url = URL(string: value, relativeTo: directory)?.absoluteURL,
              url.scheme == base.scheme, url.host == base.host, url.port == base.port else {
            throw ClientError.message("Indirizzo di riproduzione non valido.")
        }
        return url
    }

    private func mediaURL(_ url: URL) throws -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
            throw ClientError.message("Indirizzo di riproduzione non valido.")
        }
        var query = parts.queryItems ?? []
        if !query.contains(where: { $0.name.caseInsensitiveCompare("api_key") == .orderedSame }) {
            query.append(URLQueryItem(name: "api_key", value: token))
        }
        parts.queryItems = query
        guard let result = parts.url else { throw ClientError.message("Indirizzo di riproduzione non valido.") }
        return result
    }

    func stream(_ item: MediaItem, forceTranscode: Bool = false,
                audioIndex: Int? = nil, subtitleIndex: Int? = nil, sourceID: String? = nil) async throws -> Stream {
        let bitrate = forceTranscode ? 80_000_000 : 1_000_000_000
        let profile: [String: Any] = [
            "Name": "Loona macOS",
            "MaxStreamingBitrate": bitrate,
            "MaxStaticBitrate": bitrate,
            "DirectPlayProfiles": [
                ["Type": "Video", "Container": "mp4,m4v,mov",
                 "VideoCodec": "h264,hevc", "AudioCodec": "aac,ac3,eac3,mp3,alac"]
            ],
            "TranscodingProfiles": [
                ["Type": "Video", "Container": "ts", "Protocol": "hls", "Context": "Streaming",
                 "VideoCodec": "h264", "AudioCodec": "eac3,ac3,aac", "MaxAudioChannels": "8",
                 "MinSegments": 1, "BreakOnNonKeyFrames": true]
            ],
            "SubtitleProfiles": [
                ["Format": "vtt", "Method": "External"],
                ["Format": "vtt", "Method": "Hls"]
            ]
        ]
        // -1 means "no subtitles". It must not force a stream selection on the server.
        let chosenSubtitle = (subtitleIndex ?? -1) == -1 ? nil : subtitleIndex
        let selecting = audioIndex != nil || chosenSubtitle != nil
        var body: [String: Any] = [
            "UserId": userID, "IsPlayback": true, "EnableDirectPlay": !forceTranscode && !selecting,
            "EnableDirectStream": !forceTranscode && !selecting, "EnableTranscoding": true,
            "MaxStreamingBitrate": bitrate, "DeviceProfile": profile
        ]
        if let sourceID { body["MediaSourceId"] = sourceID }
        if let audioIndex { body["AudioStreamIndex"] = audioIndex }
        body["SubtitleStreamIndex"] = chosenSubtitle ?? -1
        let data = try await send(endpoint("Items/\(item.id)/PlaybackInfo", [URLQueryItem(name: "UserId", value: userID)]), body: body)
        let info = try JSONDecoder().decode(PlaybackInfo.self, from: data)
        let sources = (info.MediaSources ?? []).enumerated().sorted { lhs, rhs in
            func preference(_ source: PlaybackInfo.Source) -> Int {
                if source.SupportsDirectPlay == true { return 2 }
                if source.SupportsDirectStream == true { return 1 }
                return 0
            }
            let left = preference(lhs.element), right = preference(rhs.element)
            if left != right { return left > right }
            if lhs.element.Bitrate != rhs.element.Bitrate { return (lhs.element.Bitrate ?? 0) > (rhs.element.Bitrate ?? 0) }
            return lhs.offset < rhs.offset
        }.map(\.element)
        guard let source = sourceID.flatMap({ id in sources.first { $0.Id == id } }) ?? (sourceID == nil ? sources.first : nil) else {
            throw ClientError.message("Emby non ha restituito una sorgente riproducibile" +
                (info.ErrorCode.map { " (\($0))" } ?? "") + ".")
        }
        let url: URL
        let method: String
        if forceTranscode {
            guard let relative = source.TranscodingUrl, !relative.isEmpty else {
                throw ClientError.message("Emby non ha fornito uno stream convertito compatibile.")
            }
            url = try playbackURL(relative)
            method = "Transcode"
        } else if selecting {
            // A static file URL cannot select an audio stream on the server.
            guard let relative = [source.TranscodingUrl, source.DirectStreamUrl]
                .compactMap({ $0 }).first(where: { !$0.isEmpty }) else {
                throw ClientError.message("Emby non ha restituito uno stream con le tracce selezionate.")
            }
            var parts = URLComponents(url: try playbackURL(relative), resolvingAgainstBaseURL: true)!
            var query = parts.queryItems ?? []
            // Emby answers 500 on HLS segments when AudioStreamIndex is a
            // non-default track and SubtitleStreamIndex=-1 is in the URL.
            // Send SubtitleStreamIndex only when a subtitle is really selected.
            query.removeAll {
                let name = $0.name.lowercased()
                return name == "audiostreamindex" || name == "subtitlestreamindex" || name == "static"
            }
            if let audioIndex { query.append(URLQueryItem(name: "AudioStreamIndex", value: String(audioIndex))) }
            if let chosenSubtitle { query.append(URLQueryItem(name: "SubtitleStreamIndex", value: String(chosenSubtitle))) }
            parts.queryItems = query
            guard let selectedURL = parts.url else { throw ClientError.message("Stream non valido.") }
            url = selectedURL
            method = source.TranscodingUrl?.isEmpty == false ? "Transcode" : "DirectStream"
        } else if source.SupportsDirectPlay == true {
            url = try endpoint("Videos/\(item.id)/stream", [
                URLQueryItem(name: "Static", value: "true"),
                URLQueryItem(name: "MediaSourceId", value: source.Id),
                URLQueryItem(name: "PlaySessionId", value: info.PlaySessionId ?? UUID().uuidString)
            ])
            method = "DirectPlay"
        } else if source.SupportsDirectStream == true, let direct = source.DirectStreamUrl, !direct.isEmpty {
            url = try playbackURL(direct)
            method = "DirectStream"
        } else if let relative = source.TranscodingUrl, !relative.isEmpty {
            url = try playbackURL(relative)
            method = "Transcode"
        } else if source.SupportsDirectStream == true {
            url = try endpoint("Videos/\(item.id)/stream", [
                URLQueryItem(name: "Static", value: "true"),
                URLQueryItem(name: "MediaSourceId", value: source.Id),
                URLQueryItem(name: "PlaySessionId", value: info.PlaySessionId ?? UUID().uuidString)
            ])
            method = "DirectStream"
        } else { throw ClientError.message("Il server non offre uno stream compatibile.") }
        let asset = AVURLAsset(url: try mediaURL(url),
                               options: ["AVURLAssetHTTPHeaderFieldsKey": ["X-Emby-Token": token]])
        return Stream(asset: asset, sourceID: source.Id, sessionID: info.PlaySessionId, method: method,
                      tracks: source.MediaStreams ?? [])
    }

    func subtitleData(itemID: String, sourceID: String, index: Int) async throws -> Data {
        try await send(endpoint("Videos/\(itemID)/\(sourceID)/Subtitles/\(index)/Stream.vtt"))
    }

    func searchSubtitles(itemID: String, sourceID: String, language: String) async throws -> [RemoteSubtitle] {
        let data = try await send(endpoint("Items/\(itemID)/RemoteSearch/Subtitles/\(language)", [
            URLQueryItem(name: "MediaSourceId", value: sourceID)
        ]))
        return try JSONDecoder().decode([RemoteSubtitle].self, from: data)
    }

    private func subtitleIndexes(itemID: String, sourceID: String) async throws -> [(Int, String)] {
        let data = try await send(endpoint("Items/\(itemID)/PlaybackInfo", [
            URLQueryItem(name: "UserId", value: userID)
        ]), body: ["UserId": userID, "IsPlayback": false])
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let sources = root?["MediaSources"] as? [[String: Any]] ?? []
        let source = sources.first { $0["Id"] as? String == sourceID }
        let streams = source?["MediaStreams"] as? [[String: Any]] ?? []
        return streams.compactMap { stream in
            guard stream["Type"] as? String == "Subtitle",
                  stream["IsExternal"] as? Bool == true,
                  stream["IsTextSubtitleStream"] as? Bool != false,
                  let index = stream["Index"] as? Int else { return nil }
            return (index, (stream["Language"] as? String ?? "").lowercased())
        }
    }

    func downloadSubtitle(itemID: String, sourceID: String, subtitle: RemoteSubtitle) async throws -> Data {
        let before = Set((try? await subtitleIndexes(itemID: itemID, sourceID: sourceID))?.map { $0.0 } ?? [])
        let escaped = subtitle.Id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? subtitle.Id
        let root = try endpoint("Items/\(itemID)/RemoteSearch/Subtitles")
        guard var target = URLComponents(url: root, resolvingAgainstBaseURL: false) else {
            throw ClientError.message("Indirizzo del sottotitolo non valido.")
        }
        target.percentEncodedPath += "/" + escaped
        guard let downloadURL = target.url else { throw ClientError.message("Indirizzo del sottotitolo non valido.") }
        _ = try await send(downloadURL, body: [:])
        for attempt in 0..<4 {
            let indexes = (try? await subtitleIndexes(itemID: itemID, sourceID: sourceID)) ?? []
            let language = (subtitle.Language ?? "").lowercased()
            let chosen = indexes.first { !before.contains($0.0) && (language.isEmpty || $0.1 == language) }
                ?? indexes.first { !before.contains($0.0) }
                ?? (attempt == 3 ? indexes.first { !language.isEmpty && $0.1 == language } : nil)
            if let chosen {
                return try await send(endpoint("Videos/\(itemID)/\(sourceID)/Subtitles/\(chosen.0)/Stream.vtt"))
            }
            if attempt < 3 { try await Task.sleep(nanoseconds: 1_000_000_000) }
        }
        throw ClientError.message("Emby ha scaricato il sottotitolo, ma non è ancora disponibile. Aggiorna la libreria e riprova.")
    }

    func report(_ event: String, item: MediaItem, stream: Stream, seconds: Double, paused: Bool) async {
        var body: [String: Any] = [
            "ItemId": item.id, "MediaSourceId": stream.sourceID, "PlayMethod": stream.method,
            "PositionTicks": Int64(max(0, seconds) * 10_000_000), "IsPaused": paused,
            "CanSeek": true
        ]
        if let session = stream.sessionID { body["PlaySessionId"] = session }
        let path: String
        switch event {
        case "Start": path = "Sessions/Playing"
        case "Stop": path = "Sessions/Playing/Stopped"
        default: path = "Sessions/Playing/Progress"; body["EventName"] = event
        }
        _ = try? await send(endpoint(path), body: body)
    }

    func download(_ item: MediaItem, into directory: URL) async throws -> URL {
        guard item.canDownload else { throw ClientError.message("Il server non consente il download.") }
        let url = try endpoint("Items/\(item.id)/Download")
        let (temporary, response) = try await URLSession.shared.download(for: request(url))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: temporary)
            throw ClientError.message("Download rifiutato dal server.")
        }
        let ext = (response.suggestedFilename as NSString?)?.pathExtension
        guard let ext, !ext.isEmpty, ext.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            try? FileManager.default.removeItem(at: temporary)
            throw ClientError.message("Il server non ha indicato il formato del file.")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    func logout() async {
        if connected { _ = try? await send(endpoint("Sessions/Logout"), body: [:]) }
        disconnect()
    }

    func sharedSettings() async throws -> [String: String] {
        let data = try await send(endpoint("DisplayPreferences/loona-settings", [
            URLQueryItem(name: "userId", value: userID),
            URLQueryItem(name: "client", value: "Loona")
        ]))
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let prefs = object["CustomPrefs"] as? [String: String] else { return [:] }
        return prefs.filter { !$0.value.isEmpty }
    }

    func saveSharedSettings(_ prefs: [String: String]) async throws {
        let url = try endpoint("DisplayPreferences/loona-settings", [
            URLQueryItem(name: "userId", value: userID)
        ])
        let req = try request(url, body: [
            "Id": "loona-settings",
            "UserId": userID,
            "Client": "Loona",
            "CustomPrefs": prefs
        ])
        let (_, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ClientError.message("Salvataggio impostazioni condivise non riuscito.")
        }
    }

    func handoff() async throws -> [String: String] {
        let data = try await send(endpoint(HandoffIdentity.path, [
            URLQueryItem(name: "userId", value: userID),
            URLQueryItem(name: "client", value: "Loona")
        ]))
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let prefs = object["CustomPrefs"] as? [String: String] else { return [:] }
        return prefs.filter { !$0.value.isEmpty }
    }

    func saveHandoff(_ prefs: [String: String]) async throws {
        let url = try endpoint(HandoffIdentity.path, [URLQueryItem(name: "userId", value: userID)])
        let req = try request(url, body: [
            "Id": HandoffIdentity.preferenceID,
            "UserId": userID,
            "Client": "Loona",
            "CustomPrefs": prefs
        ])
        let (_, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ClientError.message("Aggiornamento handoff non riuscito.")
        }
    }

    func item(id: String) async throws -> MediaItem? {
        let data = try await send(endpoint("Users/\(userID)/Items/\(id)"))
        return try? JSONDecoder().decode(RemoteItem.self, from: data).item
    }

    func deleteItem(_ item: MediaItem) async throws {
        let url = try endpoint("Items/\(item.id)")
        var req = try request(url)
        req.httpMethod = "DELETE"
        let (_, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { throw ClientError.sessionExpired }
            if code == 403 { throw ClientError.message("Eliminazione non consentita per questo account Emby.") }
            throw ClientError.message("Il server ha risposto con errore \(code).")
        }
    }

    func setWatched(_ item: MediaItem, watched: Bool) async throws {
        let url = try endpoint("Users/\(userID)/PlayedItems/\(item.id)")
        if watched { _ = try await send(url, body: [:]) }
        else {
            var req = try request(url)
            req.httpMethod = "DELETE"
            let (_, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw ClientError.message("Impossibile aggiornare il server.")
            }
        }
    }
}

import AVFoundation
private extension String { var withLeadingSlash: String { "/" + self } }
