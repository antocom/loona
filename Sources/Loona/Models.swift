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
    var isRemote: Bool { filePath == nil }
    var subtitle: String {
        [year.map(String.init), kind == "Video" ? nil : kind].compactMap { $0 }.joined(separator: " · ")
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
    let RunTimeTicks: Int64?
    let UserData: UserState?
    struct UserState: Decodable {
        let PlaybackPositionTicks: Int64?
        let Played: Bool?
    }
    var item: MediaItem {
        MediaItem(id: Id, title: Name, kind: Type ?? "Video", imageTag: ImageTags?["Primary"],
                  year: ProductionYear, overview: Overview, ticks: RunTimeTicks,
                  position: UserData?.PlaybackPositionTicks, watched: UserData?.Played ?? false, canDownload: CanDownload ?? false)
    }
}

struct ItemList: Decodable { let Items: [RemoteItem] }
struct LoginResult: Decodable {
    struct UserInfo: Decodable { let Id: String }
    let User: UserInfo
    let AccessToken: String
}
struct PlaybackInfo: Decodable {
    struct Source: Decodable {
        let Id: String
        let DirectStreamUrl: String?
        let TranscodingUrl: String?
        let SupportsDirectStream: Bool?
        let SupportsDirectPlay: Bool?
        let Container: String?
    }
    let MediaSources: [Source]
    let PlaySessionId: String?
}

enum ClientError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let message): return message }
    }
}
