import Foundation

/// Opens a direct video link (MP4, HLS, WebDAV) without an Emby item.
enum DirectLink {
    static let recentKey = "recentLinks"
    static let limit = 10

    static func parse(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    static func title(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? (url.host ?? "Link") : name
    }

    static func item(for url: URL) -> MediaItem {
        MediaItem(id: "link:\(url.host ?? "")", title: title(for: url),
                  kind: "Video", directURL: url.absoluteString)
    }

    static func recent(from defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: recentKey) ?? []
    }

    @discardableResult
    static func remember(_ input: String, defaults: UserDefaults = .standard) -> [String] {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let others = recent(from: defaults).filter { $0 != value }
        let list = Array(([value] + others).prefix(limit))
        defaults.set(list, forKey: recentKey)
        return list
    }
}
