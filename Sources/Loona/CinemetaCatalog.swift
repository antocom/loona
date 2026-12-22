import SwiftUI
import Foundation

struct CinemaTitle: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let type: String
    var releaseInfo: String?
    var poster: String?
    var background: String?
    var logo: String?
    var description: String?
    var cast: [String]?
    var director: [String]?
    var genre: [String]?
    var genres: [String]?
    var imdbRating: String?
    var trailerStreams: [CinemaTrailer]?

    var year: String { String((releaseInfo ?? "").prefix(4)) }
    var kind: String { type == "series" ? "series" : "movie" }
    var posterURL: URL? { Self.imageURL(poster) }
    var backgroundURL: URL? { Self.imageURL(background) }
    var logoURL: URL? { Self.imageURL(logo) }
    var trailerURL: URL? { trailerStreams?.compactMap(\.urlValue).first }

    private static func imageURL(_ value: String?) -> URL? {
        guard let value, let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }
}

struct CinemaTrailer: Codable, Hashable {
    var ytId: String?
    var url: String?
    var title: String?

    var urlValue: URL? {
        if let url, let value = URL(string: url),
           ["https", "http"].contains(value.scheme?.lowercased() ?? ""), value.host != nil {
            return value
        }
        if let ytId, !ytId.isEmpty {
            return URL(string: "https://www.youtube.com/watch?v=\(ytId)")
        }
        return nil
    }
}

struct CinemaPerson: Hashable, Identifiable {
    let name: String
    var role: String
    var id: String { name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current) }
}

struct CinemaSearchPage {
    let titles: [CinemaTitle]
    let nextSkip: Int?
}

actor CinemetaCatalog {
    static let shared = CinemetaCatalog()
    private var cache: [String: CinemaTitle] = [:]
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 25
        config.urlCache = URLCache.shared
        session = URLSession(configuration: config)
    }

    private struct MetaResponse: Decodable { let meta: CinemaTitle? }
    private struct CatalogResponse: Decodable { let metas: [CinemaTitle]; let hasMore: Bool? }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: "https://v3-cinemeta.strem.io/" + path) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("Loona/0.3 (macOS media catalog)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func encode(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#%&=")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    func title(id: String, kind: String) async throws -> CinemaTitle {
        guard id.hasPrefix("tt"), id.dropFirst(2).allSatisfy(\.isNumber),
              kind == "movie" || kind == "series" else { throw URLError(.badURL) }
        let key = kind + "/" + id
        if let cached = cache[key] { return cached }
        let response: MetaResponse = try await get("meta/" + key + ".json")
        guard let title = response.meta else { throw URLError(.resourceUnavailable) }
        cache[key] = title
        return title
    }

    func resolve(_ item: MediaItem) async throws -> CinemaTitle? {
        let kind = item.kind == "Series" ? "series" : "movie"
        if let id = item.imdbID, id.hasPrefix("tt") { return try await title(id: id, kind: kind) }
        let result: CatalogResponse = try await get("catalog/\(kind)/top/search=\(encode(item.title)).json")
        let matches = result.metas.filter {
            $0.name.compare(item.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                && (item.year == nil || $0.year == item.year.map(String.init))
        }
        guard matches.count == 1 else { return nil }
        return try await title(id: matches[0].id, kind: kind)
    }

    func similar(to title: CinemaTitle) async throws -> [CinemaTitle] {
        guard let genre = (title.genres ?? title.genre)?.first else { return [] }
        let response: CatalogResponse = try await get("catalog/\(title.kind)/top/genre=\(encode(genre)).json")
        return Array(response.metas.filter { $0.id != title.id }.prefix(24))
    }

    func filmography(name: String, kind: String, skip: Int = 0, directorsOnly: Bool = false) async throws -> CinemaSearchPage {
        let extra = skip > 0 ? "&skip=\(skip)" : ""
        let response: CatalogResponse = try await get("catalog/\(kind)/top/search=\(encode(name))\(extra).json")
        let candidates = response.metas
        let normalized = CinemaPerson(name: name, role: "").id
        var matches: [CinemaTitle] = []
        // Verify credits before displaying a search hit as a person's work.
        for start in stride(from: 0, to: candidates.count, by: 5) {
            if Task.isCancelled { break }
            let batch = Array(candidates[start..<min(start + 5, candidates.count)])
            let verified = await withTaskGroup(of: CinemaTitle?.self, returning: [CinemaTitle].self) { group in
                for candidate in batch {
                    group.addTask {
                        guard let full = try? await self.title(id: candidate.id, kind: kind) else { return nil }
                        let names = (full.director ?? []) + (directorsOnly ? [] : (full.cast ?? []))
                        return names.contains { CinemaPerson(name: $0, role: "").id == normalized } ? full : nil
                    }
                }
                var found: [CinemaTitle] = []
                for await result in group { if let result { found.append(result) } }
                return found
            }
            let ids = Set(verified.map(\.id))
            matches += batch.filter { ids.contains($0.id) }.compactMap { candidate in verified.first { $0.id == candidate.id } }
        }
        let hasMore = response.hasMore ?? (candidates.count >= 20)
        return CinemaSearchPage(titles: matches, nextSkip: hasMore && !candidates.isEmpty ? skip + candidates.count : nil)
    }

    func directed(by names: [String], excluding id: String) async -> [CinemaTitle] {
        var found: [CinemaTitle] = []
        for name in names {
            if Task.isCancelled { break }
            if let page = try? await filmography(name: name, kind: "movie", directorsOnly: true) {
                found += page.titles
            }
        }
        var seen = Set<String>([id])
        return found.filter { seen.insert($0.id).inserted }
    }
}

struct CinemaTitleCard: View {
    let title: CinemaTitle
    var landscape = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let urls = (landscape
                    ? [title.backgroundURL, ArtworkURLs.background(imdbID: title.id), title.posterURL, ArtworkURLs.poster(imdbID: title.id)]
                    : [title.posterURL, ArtworkURLs.poster(imdbID: title.id), title.backgroundURL]).compactMap { $0 }
                RemoteArtwork(urls: urls)
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            }.aspectRatio(landscape ? 16 / 9 : 0.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(title.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text)
            Text([title.year, title.kind == "series" ? "Serie TV" : "Film"].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 12)).foregroundStyle(LoonaStyle.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CinemaTitleButton: View {
    @EnvironmentObject var store: AppStore
    let title: CinemaTitle
    let navigate: (DetailRoute) -> Void
    var landscape = false

    var body: some View {
        Button {
            if let item = (store.remote + store.local).first(where: { $0.imdbID == title.id }) {
                navigate(.media(item))
            } else {
                navigate(.cinemaTitle(title))
            }
        } label: {
            CinemaTitleCard(title: title, landscape: landscape)
        }.buttonStyle(.plain)
    }
}

struct CinemaTitlePage: View {
    let title: CinemaTitle
    let navigate: (DetailRoute) -> Void
    @State private var full: CinemaTitle?
    @State private var similar: [SuggestedTitle] = []
    @State private var directed: [SuggestedTitle] = []
    @State private var error: String?

    private var displayed: CinemaTitle { full ?? title }
    private var people: [CreditSource] {
        var seen = Set<String>()
        return ((displayed.director ?? []).map { CinemaPerson(name: $0, role: "Regia") }
            + (displayed.cast ?? []).map { CinemaPerson(name: $0, role: "Cast") })
            .filter { seen.insert($0.id).inserted }.map { .cinema($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer(minLength: 0)
                DetailEyebrow(text: "CATALOGO CINEMETA")
                CatalogLogoTitle(title: displayed.name, logoURL: displayed.logoURL)
                Text(displayed.year).foregroundStyle(LoonaStyle.muted)
                if let trailer = displayed.trailerURL {
                    InlineLink("Guarda trailer", destination: trailer)
                        .font(.system(size: 14, weight: .semibold))
                }
                if displayed.kind == "movie" {
                    RadarrAddButton(candidate: RadarrMovieCandidate(title: displayed.name,
                                                                   year: Int(displayed.year), tmdbID: nil, imdbID: displayed.id))
                } else {
                    SonarrAddButton(candidate: SonarrSeriesCandidate(title: displayed.name,
                                                                    year: Int(displayed.year), tvdbID: nil,
                                                                    imdbID: displayed.id))
                }
            }.frame(minHeight: 300, alignment: .bottomLeading)
            if let description = displayed.description, !description.isEmpty {
                Text(description).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    .foregroundStyle(LoonaStyle.text).frame(maxWidth: 820, alignment: .leading)
            }
            if let error { Text(error).foregroundStyle(LoonaStyle.muted) }
            CatalogShelves(cast: people, similar: similar, directed: directed, navigate: navigate)
        }
        .background(alignment: .top) {
            CatalogBackdrop(urls: [displayed.backgroundURL, ArtworkURLs.background(imdbID: displayed.id),
                                   displayed.posterURL].compactMap { $0 })
        }
        .task(id: title.id) {
            do {
                let catalog = CinemetaCatalog.shared
                let result = try await catalog.title(id: title.id, kind: title.kind)
                guard !Task.isCancelled else { return }
                full = result
                if result.kind == "movie" {
                    similar = ((try? await catalog.similar(to: result)) ?? []).map { .cinema($0) }
                    directed = await catalog.directed(by: result.director ?? [], excluding: result.id).map { .cinema($0) }
                }
            } catch {
                if !Task.isCancelled { self.error = "Catalogo esterno non disponibile." }
            }
        }
    }
}

struct CinemaPersonPage: View {
    let person: CinemaPerson
    let navigate: (DetailRoute) -> Void
    @State private var titles: [CinemaTitle] = []
    @State private var movieSkip: Int? = 0
    @State private var seriesSkip: Int? = 0
    @State private var loading = false
    @State private var error: String?
    @State private var photoCredit: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 20) {
                CreditPortrait(source: .cinema(person), onCredit: { photoCredit = $0 }).frame(width: 120, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 9) {
                    DetailEyebrow(text: "PERSONA · CINEMETA")
                    Text(person.name).font(.system(size: 38, weight: .bold)).foregroundStyle(LoonaStyle.text)
                    if let photoCredit {
                        InlineLink("Foto · Wikipedia ↗", destination: photoCredit).font(.system(size: 12))
                    }
                }
            }
            Text("Filmografia").font(.system(size: 24, weight: .bold)).foregroundStyle(LoonaStyle.text)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 18)], spacing: 20) {
                ForEach(titles, id: \.id) { title in
                    CinemaTitleButton(title: title, navigate: navigate)
                }
            }
            if loading { ProgressView() }
            if let error { Text(error).foregroundStyle(LoonaStyle.muted) }
            if movieSkip != nil || seriesSkip != nil {
                Button("Carica altri titoli") { Task { await loadMore() } }
                    .buttonStyle(LoonaActionStyle()).disabled(loading)
            }
        }
        .task(id: person.id) {
            titles = []
            movieSkip = 0
            seriesSkip = 0
            await loadMore()
        }
    }

    private func loadMore() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        error = nil
        for kind in ["movie", "series"] {
            guard let skip = kind == "movie" ? movieSkip : seriesSkip else { continue }
            do {
                let page = try await CinemetaCatalog.shared.filmography(name: person.name, kind: kind, skip: skip)
                guard !Task.isCancelled else { return }
                var seen = Set(titles.map(\.id))
                titles += page.titles.filter { seen.insert($0.id).inserted }
                if kind == "movie" { movieSkip = page.nextSkip } else { seriesSkip = page.nextSkip }
            } catch {
                if !Task.isCancelled { self.error = "Impossibile caricare altri titoli dal catalogo." }
            }
        }
    }
}
