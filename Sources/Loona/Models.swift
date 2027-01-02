import Foundation

struct MediaItem: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var kind: String
    var filePath: String?
    var imageTag: String?
    var year: Int?
    var overview: String?
    var ticks: Int64?
    var position: Int64?
    var watched: Bool = false
    var canDownload: Bool = false
    var seriesID: String?
    var seasonID: String?
    var parentID: String?
    var seriesName: String?
    var index: Int?
    var parentIndex: Int?
    var sortName: String?
    var hasBackdrop: Bool?
    var imdbID: String?
    var communityRating: Double?
    var criticRating: Double?
    var dateCreated: Date? = nil
    var tmdbID: String?
    var logoTag: String? = nil
    var logoItemID: String? = nil
    var backdropItemID: String? = nil
    var directURL: String? = nil
    var isRemote: Bool { filePath == nil && directURL == nil }
    var isContainer: Bool { isRemote && (kind == "Series" || kind == "Season") }
    var subtitle: String {
        if kind == "Episode" {
            let number = parentIndex.flatMap { season in index.map { String(format: "S%02d E%02d", season, $0) } }
            return [seriesName, number].compactMap { $0 }.joined(separator: " · ")
        }
        if kind == "Season", let index { return index == 0 ? "Speciali" : "Stagione \(index)" }
        return [year.map(String.init), kind == "Video" ? nil : (kind == "Movie" ? "Film" : (kind == "Series" ? "Serie TV" : kind))].compactMap { $0 }.joined(separator: " · ")
    }
}

struct RemoteItem: Decodable {
    let Id: String
    let Name: String
    let `Type`: String?
    let CanDownload: Bool?
    let ProductionYear: Int?
    let Overview: String?
    let ImageTags: [String: String]?
    let BackdropImageTags: [String]?
    let ParentBackdropItemId: String?
    let ParentBackdropImageTags: [String]?
    let ParentLogoItemId: String?
    let ParentLogoImageTag: String?
    let ProviderIds: [String: String]?
    let CommunityRating: Double?
    let CriticRating: Double?
    let DateCreated: String?
    let RunTimeTicks: Int64?
    let SeriesId: String?
    let SeasonId: String?
    let ParentId: String?
    let SeriesName: String?
    let IndexNumber: Int?
    let ParentIndexNumber: Int?
    let SortName: String?
    let UserData: UserState?
    struct UserState: Decodable {
        let PlaybackPositionTicks: Int64?
        let Played: Bool?
    }
    var item: MediaItem {
        MediaItem(id: Id, title: Name, kind: Type ?? "Video", imageTag: ImageTags?["Primary"],
                  year: ProductionYear, overview: Overview, ticks: RunTimeTicks,
                  position: UserData?.PlaybackPositionTicks, watched: UserData?.Played ?? false, canDownload: CanDownload ?? false,
                  seriesID: SeriesId, seasonID: SeasonId, parentID: ParentId, seriesName: SeriesName,
                  index: IndexNumber, parentIndex: ParentIndexNumber, sortName: SortName,
                  hasBackdrop: BackdropImageTags?.isEmpty == false || ParentBackdropImageTags?.isEmpty == false,
                  imdbID: ProviderIds?.first { $0.key.caseInsensitiveCompare("Imdb") == .orderedSame }?.value,
                  communityRating: CommunityRating, criticRating: CriticRating,
                  dateCreated: RemoteItem.parseDate(DateCreated),
                  tmdbID: ProviderIds?.first { $0.key.caseInsensitiveCompare("Tmdb") == .orderedSame }?.value,
                  logoTag: ImageTags?["Logo"] ?? ParentLogoImageTag,
                  logoItemID: ImageTags?["Logo"] != nil ? Id : ParentLogoItemId,
                  backdropItemID: BackdropImageTags?.isEmpty == false ? Id :
                    (ParentBackdropImageTags?.isEmpty == false ? ParentBackdropItemId : nil))
    }
}

extension RemoteItem {
    /// Emby can emit fractional seconds with more than three digits;
    /// ISO8601DateFormatter needs a normalized value.
    static func parseDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: value) { return date }
        guard let dot = value.firstIndex(of: ".") else { return nil }
        let start = value.index(after: dot)
        let end = value[start...].firstIndex { !$0.isNumber } ?? value.endIndex
        let digits = String(value[start..<end])
        let normalized = digits.prefix(3).padding(toLength: 3, withPad: "0", startingAt: 0)
        let rebuilt = String(value[..<dot]) + "." + normalized + String(value[end...])
        return formatter.date(from: rebuilt)
    }
}

struct ItemList: Decodable {
    let Items: [RemoteItem]
    let TotalRecordCount: Int?
}
struct LoginResult: Decodable {
    struct UserInfo: Decodable { let Id: String }
    let User: UserInfo
    let AccessToken: String
}
struct EmbyMediaTrack: Decodable {
    let Index: Int?
    let type: String?
    enum CodingKeys: String, CodingKey {
        case Index, Language, DisplayTitle, Title, Codec, IsDefault, IsTextSubtitleStream
        case type = "Type"
    }
    let Language: String?
    let DisplayTitle: String?
    let Title: String?
    let Codec: String?
    let IsDefault: Bool?
    let IsTextSubtitleStream: Bool?

    var isText: Bool {
        if let IsTextSubtitleStream { return IsTextSubtitleStream }
        return ["srt", "subrip", "ass", "ssa", "webvtt", "vtt", "ttml", "mov_text"].contains(Codec?.lowercased() ?? "")
    }

    var name: String {
        if let DisplayTitle, !DisplayTitle.isEmpty { return DisplayTitle }
        let language = Language.flatMap { Locale.current.localizedString(forLanguageCode: $0) }
        return [Title, language, Codec?.uppercased()].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

struct PlaybackInfo: Decodable {
    struct Source: Decodable {
        let Id: String
        let DirectStreamUrl: String?
        let TranscodingUrl: String?
        let SupportsDirectStream: Bool?
        let SupportsDirectPlay: Bool?
        let Bitrate: Int?
        let Container: String?
        let MediaStreams: [EmbyMediaTrack]?
    }
    let MediaSources: [Source]?
    let PlaySessionId: String?
    let ErrorCode: String?
}

enum ClientError: LocalizedError {
    case message(String)
    case sessionExpired
    var errorDescription: String? {
        switch self {
        case .message(let message): return message
        case .sessionExpired: return "La sessione Emby è scaduta. Accedi nuovamente."
        }
    }
}

enum LibraryCatalog {
    static func alphabetical(_ items: [MediaItem]) -> [MediaItem] {
        items.sorted {
            let comparison = ($0.sortName ?? $0.title).localizedStandardCompare($1.sortName ?? $1.title)
            return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
        }
    }

    static func removing(_ item: MediaItem, from items: [MediaItem]) -> [MediaItem] {
        items.filter { entry in
            if entry.id == item.id { return false }
            if item.kind == "Series" {
                return entry.seriesID != item.id && entry.parentID != item.id
            }
            if item.kind == "Season" {
                return entry.seasonID != item.id && entry.parentID != item.id
            }
            return true
        }
    }

    static func children(of parent: MediaItem, in items: [MediaItem]) -> [MediaItem] {
        let children: [MediaItem]
        if parent.kind == "Series" {
            let seasons = items.filter { $0.kind == "Season" && ($0.seriesID == parent.id || $0.parentID == parent.id) }
            children = seasons.isEmpty
                ? items.filter { $0.kind == "Episode" && $0.seriesID == parent.id }
                : seasons
        } else if parent.kind == "Season" {
            children = items.filter { $0.kind == "Episode" && ($0.seasonID == parent.id || $0.parentID == parent.id) }
        } else { return [] }
        return children.sorted {
            if $0.kind == "Episode", $0.parentIndex != $1.parentIndex {
                return ($0.parentIndex ?? Int.max) < ($1.parentIndex ?? Int.max)
            }
            if $0.index != $1.index { return ($0.index ?? Int.max) < ($1.index ?? Int.max) }
            return ($0.sortName ?? $0.title).localizedStandardCompare($1.sortName ?? $1.title) == .orderedAscending
        }
    }
}

struct EmbyPerson: Decodable, Identifiable, Hashable {
    let Id: String?
    let Name: String
    let Role: String?
    let `Type`: String?
    var PrimaryImageTag: String? = nil
    var id: String { Id ?? Name }
}

struct EmbyExternalURL: Decodable {
    let Name: String?
    let Url: String?
    var link: URL? {
        guard let Url, let url = URL(string: Url),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }
}

struct EmbyItemDetails: Decodable {
    let People: [EmbyPerson]?
    let ExternalUrls: [EmbyExternalURL]?
    let CommunityRating: Double?
    let CriticRating: Double?
}
