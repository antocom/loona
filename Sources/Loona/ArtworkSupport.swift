import SwiftUI
import AppKit

struct RemoteArtwork: View {
    let urls: [URL]
    var fit = false
    var placeholder = true
    var fallbackTitle: String? = nil
    @State private var image: NSImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if placeholder {
                    LinearGradient(colors: [.indigo.opacity(0.55), LoonaStyle.panel],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    if image == nil {
                        Image(systemName: "film").foregroundStyle(LoonaStyle.muted)
                    }
                }
                if let image {
                    if fit {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        Image(nsImage: image).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    }
                } else if let fallbackTitle {
                    Text(fallbackTitle).font(.system(size: 42, weight: .bold)).foregroundStyle(.white)
                }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }
        .task(id: urls) {
            image = nil
            for url in urls {
                let key = "external|" + url.absoluteString
                if let cached = ArtworkCache.shared.image(for: key) {
                    image = cached
                    return
                }
                guard !Task.isCancelled else { return }
                if let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(url)),
                   let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                   let loaded = NSImage(data: data), loaded.isValid, !Task.isCancelled {
                    ArtworkCache.shared.store(loaded, for: key)
                    image = loaded
                    return
                }
            }
        }
        .accessibilityHidden(true)
    }
}

enum ArtworkURLs {
    static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Loona/0.4 (macOS media client; https://github.com/antocom/loona)", forHTTPHeaderField: "User-Agent")
        return request
    }

    static func poster(imdbID: String) -> URL? {
        guard imdbID.hasPrefix("tt"), imdbID.dropFirst(2).allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://images.metahub.space/poster/medium/\(imdbID)/img")
    }

    static func background(imdbID: String) -> URL? {
        guard imdbID.hasPrefix("tt"), imdbID.dropFirst(2).allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://images.metahub.space/background/medium/\(imdbID)/img")
    }
}

struct DetailBackdrop: View {
    let item: MediaItem
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                ArtworkView(item: item, backdrop: true, transparent: true)
                    .frame(width: geometry.size.width, height: 560)
                BackdropFade()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CatalogBackdrop: View {
    let urls: [URL]
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                RemoteArtwork(urls: urls, placeholder: false)
                    .frame(width: geometry.size.width, height: 560)
                BackdropFade()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct BackdropFade: View {
    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: LoonaStyle.background.opacity(0.90), location: 0),
                .init(color: LoonaStyle.background.opacity(0.48), location: 0.42),
                .init(color: LoonaStyle.background.opacity(0.05), location: 1)
            ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [
                .init(color: .clear, location: 0.28),
                .init(color: LoonaStyle.background.opacity(0.45), location: 0.65),
                .init(color: LoonaStyle.background, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }.frame(height: 560)
    }
}

struct PersonPhoto: Decodable {
    struct Thumbnail: Decodable { let source: URL }
    struct ContentURLs: Decodable {
        struct Desktop: Decodable { let page: URL }
        let desktop: Desktop
    }
    let type: String
    let title: String
    let thumbnail: Thumbnail?
    let content_urls: ContentURLs?
}

actor PersonPhotoCatalog {
    static let shared = PersonPhotoCatalog()
    private var cache: [String: PersonPhoto] = [:]

    func photo(named name: String) async -> PersonPhoto? {
        let key = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        if let photo = cache[key] { return photo }
        let title = name.replacingOccurrences(of: " ", with: "_")
        let url = URL(string: "https://en.wikipedia.org/api/rest_v1/page/summary")!.appendingPathComponent(title)
        guard let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(url)),
              let response = response as? HTTPURLResponse, response.statusCode == 200,
              let photo = try? JSONDecoder().decode(PersonPhoto.self, from: data),
              photo.type == "standard", photo.thumbnail != nil,
              photo.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) == key else { return nil }
        cache[key] = photo
        return photo
    }
}

struct MediaLogoTitle: View {
    @EnvironmentObject var store: AppStore
    let item: MediaItem
    var externalLogo: URL? = nil
    var fontSize: CGFloat = 44
    var maxWidth: CGFloat = 380
    var maxHeight: CGFloat = 125
    @State private var logo: NSImage?

    var body: some View {
        Group {
            if let logo {
                Image(nsImage: logo).resizable().scaledToFit()
                    .frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: .leading)
                    .accessibilityLabel(item.title)
            } else {
                Text(item.title).font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: "\(item.id)|\(externalLogo?.absoluteString ?? "")|\(item.logoTag ?? "")") {
            logo = nil
            let key = "\(store.emby.base?.absoluteString ?? "local")|logo|\(item.logoItemID ?? item.id)|\(item.logoTag ?? "")|\(externalLogo?.absoluteString ?? "")"
            if let cached = ArtworkCache.shared.image(for: key) { logo = cached; return }
            var loaded: NSImage?
            if item.isRemote, item.logoTag != nil,
               let data = try? await store.emby.logoData(item) { loaded = NSImage(data: data) }
            if loaded == nil, let externalLogo,
               let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(externalLogo)),
               let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) {
                loaded = NSImage(data: data)
            }
            if loaded == nil, externalLogo == nil, ["Movie", "Series"].contains(item.kind),
               let title = try? await CinemetaCatalog.shared.resolve(item), let url = title.logoURL,
               let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(url)),
               let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) {
                loaded = NSImage(data: data)
            }
            guard !Task.isCancelled, let loaded, loaded.isValid else { return }
            ArtworkCache.shared.store(loaded, for: key)
            logo = loaded
        }
    }
}

struct CatalogLogoTitle: View {
    let title: String
    let logoURL: URL?
    var body: some View {
        if let logoURL {
            RemoteArtwork(urls: [logoURL], fit: true, placeholder: false, fallbackTitle: title)
                .frame(width: 350, height: 110)
                .accessibilityLabel(title)
        } else {
            Text(title).font(.system(size: 42, weight: .bold)).foregroundStyle(.white)
        }
    }
}
