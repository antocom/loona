import SwiftUI
import Foundation

struct TMDBTitle: Codable, Hashable, Identifiable {
    let id: Int
    var title: String?
    var name: String?
    var original_title: String?
    var release_date: String?
    var first_air_date: String?
    var overview: String?
    var poster_path: String?
    var backdrop_path: String?
    var vote_average: Double?
    var media_type: String?

    var displayName: String { title ?? name ?? original_title ?? "Titolo sconosciuto" }
    var year: String { String((release_date ?? first_air_date ?? "").prefix(4)) }
    var kind: String { media_type == "tv" || (name != nil && title == nil) ? "tv" : "movie" }
    var imageURL: URL? { TMDBCatalog.imageURL(poster_path, size: "w500") }
    var backdropURL: URL? { TMDBCatalog.imageURL(backdrop_path, size: "w1280") }
    var link: URL { URL(string: "https://www.themoviedb.org/\(kind)/\(id)")! }

    func asKind(_ kind: String) -> Self {
        var copy = self
        copy.media_type = kind
        return copy
    }
}

struct TMDBPerson: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    var profile_path: String?
    var character: String?
    var job: String?
    var known_for_department: String?
    var biography: String?
    var imageURL: URL? { TMDBCatalog.imageURL(profile_path, size: "w342") }
    var role: String {
        if let character, !character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return character }
        return TMDBPerson.localizedJob(job ?? known_for_department ?? "")
    }
    static func localizedJob(_ raw: String) -> String {
        switch raw.lowercased() {
        case "director", "directing": return "Regia"
        case "writer", "screenplay", "story", "novel", "author", "teleplay", "writing": return "Sceneggiatura"
        case "producer", "co-producer", "associate producer", "production": return "Produzione"
        case "executive producer": return "Produzione esecutiva"
        case "composer", "original music composer", "music": return "Colonna sonora"
        case "director of photography", "cinematography", "camera": return "Fotografia"
        case "editor", "editing": return "Montaggio"
        case "production design", "art direction", "production designer", "art": return "Scenografia"
        case "costume design", "costumes": return "Costumi"
        case "makeup", "makeup artist", "hair": return "Trucco"
        case "sound", "sound designer", "sound re-recording mixer", "sound editor": return "Suono"
        case "visual effects": return "Effetti visivi"
        case "acting", "actress": return "Cast"
        case "crew": return "Troupe"
        default: return raw
        }
    }
    var link: URL { URL(string: "https://www.themoviedb.org/person/\(id)")! }
}

struct TMDBCredits: Decodable {
    var cast: [TMDBPerson]?
    var crew: [TMDBPerson]?
}

struct TMDBExternalIDs: Decodable {
    var imdb_id: String?
    var tvdb_id: Int?
}

struct TMDBVideo: Decodable, Identifiable {
    let key: String
    let site: String
    let type: String
    var official: Bool?
    var id: String { key }
    var trailerURL: URL? {
        guard site.lowercased() == "youtube", !key.isEmpty else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(key)")
    }
}

struct TMDBPage<T: Decodable>: Decodable {
    let results: [T]
    var total_pages: Int?
}

struct TMDBMovieDetails: Decodable {
    let id: Int
    var title: String?
    var name: String?
    var original_title: String?
    var release_date: String?
    var first_air_date: String?
    var overview: String?
    var poster_path: String?
    var backdrop_path: String?
    var vote_average: Double?
    var credits: TMDBCredits?
    var similar: TMDBPage<TMDBTitle>?
    var recommendations: TMDBPage<TMDBTitle>?
    var external_ids: TMDBExternalIDs?
    var videos: TMDBPage<TMDBVideo>?

    func titleItem(kind: String) -> TMDBTitle {
        TMDBTitle(id: id, title: title, name: name, original_title: original_title,
                  release_date: release_date, first_air_date: first_air_date, overview: overview,
                  poster_path: poster_path, backdrop_path: backdrop_path, vote_average: vote_average, media_type: kind)
    }
}

struct TMDBCombinedCredits: Decodable {
    var cast: [TMDBTitle]?
    var crew: [TMDBTitle]?
}

struct TMDBFind: Decodable {
    var movie_results: [TMDBTitle]?
    var tv_results: [TMDBTitle]?
}

struct TMDBEnrichment {
    let details: TMDBMovieDetails
    let cast: [TMDBPerson]
    let similar: [TMDBTitle]
    let directed: [TMDBTitle]
}

enum TMDBCatalog {
    static func imageURL(_ path: String?, size: String) -> URL? {
        guard let path, path.hasPrefix("/") else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/\(size)\(path)")
    }

    private static func get<T: Decodable>(_ path: String, key: String, query: [URLQueryItem] = []) async throws -> T {
        var components = URLComponents(string: "https://api.themoviedb.org/3/" + path)!
        components.queryItems = query + [URLQueryItem(name: "api_key", value: key)]
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func localized(_ extra: [URLQueryItem] = []) -> [URLQueryItem] {
        [URLQueryItem(name: "language", value: "it-IT")] + extra
    }

    static func resolve(_ item: MediaItem, key: String) async throws -> TMDBTitle? {
        let kind = item.kind == "Series" ? "tv" : "movie"
        if let id = item.tmdbID, let number = Int(id), number > 0 {
            return TMDBTitle(id: number, media_type: kind)
        }
        if let imdb = item.imdbID, imdb.hasPrefix("tt") {
            let found: TMDBFind = try await get("find/\(imdb)", key: key,
                query: localized([URLQueryItem(name: "external_source", value: "imdb_id")]))
            let matches = item.kind == "Series" ? found.tv_results : found.movie_results
            if let title = matches?.first { return title.asKind(item.kind == "Series" ? "tv" : "movie") }
        }
        let results: TMDBPage<TMDBTitle> = try await get("search/\(kind)", key: key,
            query: localized([URLQueryItem(name: "query", value: item.title)]))
        let exact = results.results.filter {
            $0.displayName.compare(item.title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                && (item.year == nil || $0.year == item.year.map(String.init))
        }
        return exact.count == 1 ? exact[0].asKind(kind) : nil
    }

    static func details(_ title: TMDBTitle, key: String) async throws -> TMDBMovieDetails {
        try await get("\(title.kind)/\(title.id)", key: key,
                      query: localized([URLQueryItem(name: "append_to_response", value: "credits,similar,recommendations,external_ids,videos")]))
    }

    static func credits(_ person: TMDBPerson, key: String) async throws -> TMDBCombinedCredits {
        try await get("person/\(person.id)/combined_credits", key: key, query: localized())
    }

    static func person(_ person: TMDBPerson, key: String) async throws -> TMDBPerson {
        try await get("person/\(person.id)", key: key, query: localized())
    }

    static func findPerson(named name: String, key: String) async throws -> TMDBPerson? {
        let page: TMDBPage<TMDBPerson> = try await get("search/person", key: key,
            query: localized([URLQueryItem(name: "query", value: name)]))
        let matches = page.results.filter {
            $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        return matches.count == 1 ? matches[0] : nil
    }

    struct CrewCredits: Decodable {
        struct Credit: Decodable {
            let id: Int
            var title: String?
            var name: String?
            var original_title: String?
            var release_date: String?
            var first_air_date: String?
            var overview: String?
            var poster_path: String?
            var backdrop_path: String?
            var vote_average: Double?
            var media_type: String?
            var job: String?
            var titleItem: TMDBTitle {
                TMDBTitle(id: id, title: title, name: name, original_title: original_title,
                          release_date: release_date, first_air_date: first_air_date, overview: overview,
                          poster_path: poster_path, backdrop_path: backdrop_path, vote_average: vote_average, media_type: media_type)
            }
        }
        var crew: [Credit]?
    }

    static func directed(by person: TMDBPerson, key: String) async throws -> [TMDBTitle] {
        let credits: CrewCredits = try await get("person/\(person.id)/movie_credits", key: key, query: localized())
        return (credits.crew ?? []).filter { $0.job?.lowercased() == "director" }.map { $0.titleItem.asKind("movie") }
    }

    static func enrichment(_ title: TMDBTitle, key: String) async throws -> TMDBEnrichment {
        let details = try await Self.details(title, key: key)
        var seenPeople = Set<Int>()
        let cast = ((details.credits?.cast ?? []) + (details.credits?.crew ?? []).filter {
            $0.job?.lowercased() == "director"
        }).filter { seenPeople.insert($0.id).inserted }
        var seenTitles = Set<Int>([title.id])
        let similar = ((details.recommendations?.results ?? []) + (details.similar?.results ?? []))
            .filter { seenTitles.insert($0.id).inserted }.map { $0.asKind(title.kind) }
        var directed: [TMDBTitle] = []
        if title.kind == "movie" {
            let directors = (details.credits?.crew ?? []).filter { $0.job?.lowercased() == "director" }
            directed = await withTaskGroup(of: [TMDBTitle].self, returning: [TMDBTitle].self) { group in
                for director in directors {
                    group.addTask { (try? await Self.directed(by: director, key: key)) ?? [] }
                }
                var titles: [TMDBTitle] = []
                for await result in group { titles += result }
                return titles
            }
            var seen = Set<Int>([title.id])
            directed = directed.filter { seen.insert($0.id).inserted }
                .sorted { ($0.year, $0.displayName) > ($1.year, $1.displayName) }
        }
        return TMDBEnrichment(details: details, cast: cast, similar: similar, directed: directed)
    }

    static func validate(key: String) async throws {
        struct Configuration: Decodable {
            struct Images: Decodable {}
            let images: Images?
        }
        let _: Configuration = try await get("configuration", key: key)
    }
}

struct TMDBArtwork: View {
    let url: URL?
    var fallback: URL? = nil
    var body: some View {
        RemoteArtwork(urls: [url, fallback].compactMap { $0 })
    }
}

struct TMDBTitleCard: View {
    let title: TMDBTitle
    var landscape = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                TMDBArtwork(url: landscape ? title.backdropURL : title.imageURL, fallback: landscape ? title.imageURL : nil)
                    .frame(width: geo.size.width, height: geo.size.height)
            }.aspectRatio(landscape ? 16 / 9 : 0.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(title.displayName).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text).lineLimit(2)
            Text([title.year, title.kind == "tv" ? "Serie TV" : "Film"].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.system(size: 12)).foregroundStyle(LoonaStyle.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CatalogTitleButton: View {
    @EnvironmentObject var store: AppStore
    let title: TMDBTitle
    let navigate: (DetailRoute) -> Void
    var landscape = false

    private var libraryItem: MediaItem? {
        (store.remote + store.local).first {
            $0.tmdbID == String(title.id) && (($0.kind == "Series") == (title.kind == "tv"))
        }
    }

    var body: some View {
        Button {
            if let libraryItem { navigate(.media(libraryItem)) }
            else { navigate(.tmdbTitle(title)) }
        } label: {
            TMDBTitleCard(title: title, landscape: landscape)
        }.buttonStyle(.plain)
    }
}

struct CatalogShelves: View {
    let cast: [CreditSource]
    let similar: [SuggestedTitle]
    let directed: [SuggestedTitle]
    let navigate: (DetailRoute) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !cast.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    heading("Cast e regia")
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 14) {
                            ForEach(cast) { person in
                                Button { navigate(person.route) } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        CreditPortrait(source: person).frame(width: 108, height: 132)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                        Text(person.name).font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(LoonaStyle.text).lineLimit(2)
                                            .frame(width: 108, height: 34, alignment: .topLeading)
                                        Text(person.role).font(.system(size: 12)).foregroundStyle(LoonaStyle.muted).lineLimit(1)
                                            .frame(width: 108, height: 16, alignment: .topLeading)
                                    }.frame(width: 108, alignment: .topLeading)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            shelf("Film simili", titles: similar)
            shelf("Dallo stesso regista", titles: directed)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
    }

    @ViewBuilder private func shelf(_ label: String, titles: [SuggestedTitle]) -> some View {
        if !titles.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                heading(label)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(titles) { title in
                            switch title {
                            case .tmdb(let entry):
                                CatalogTitleButton(title: entry, navigate: navigate, landscape: true).frame(width: 205)
                            case .imdb(let entry):
                                Button { navigate(.imdbTitle(entry)) } label: {
                                    ExternalTitleCard(title: entry).frame(width: 205)
                                }.buttonStyle(.plain)
                            case .library(let entry):
                                Button { navigate(.media(entry)) } label: {
                                    LandscapeTitleCard(item: entry).frame(width: 205)
                                }.buttonStyle(.plain)
                            case .cinema(let entry):
                                CinemaTitleButton(title: entry, navigate: navigate, landscape: true).frame(width: 205)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct TMDBTitlePage: View {
    let title: TMDBTitle
    let navigate: (DetailRoute) -> Void
    @AppStorage("tmdbAPIKey") private var key = ""
    @State private var enrichment: TMDBEnrichment?
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            ZStack(alignment: .leading) {
                GeometryReader { geo in
                    TMDBArtwork(url: title.backdropURL ?? title.imageURL)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                LinearGradient(colors: [LoonaStyle.background.opacity(0.98), LoonaStyle.background.opacity(0.25)],
                               startPoint: .leading, endPoint: .trailing)
                VStack(alignment: .leading, spacing: 12) {
                    DetailEyebrow(text: title.kind == "tv" ? "SERIE TV · TMDB" : "FILM · TMDB")
                    Text(title.displayName).font(.system(size: 42, weight: .bold)).foregroundStyle(.white)
                    if !title.year.isEmpty { Text(title.year).foregroundStyle(LoonaStyle.muted) }
                    if let rating = enrichment?.details.vote_average ?? title.vote_average, rating > 0 {
                        DetailRating(label: "TMDB", value: String(format: "%.1f / 10", rating), color: .yellow)
                    }
                    InlineLink("Apri su TMDB ↗", destination: title.link).font(.system(size: 14, weight: .semibold))
                    if let video = enrichment?.details.videos?.results.first(where: { $0.type == "Trailer" && $0.official == true }) ?? enrichment?.details.videos?.results.first(where: { $0.type == "Trailer" }),
                       let trailer = video.trailerURL {
                        InlineLink("Guarda trailer", destination: trailer)
                            .font(.system(size: 14, weight: .semibold))
                    }
                    if title.kind == "movie" {
                        RadarrAddButton(candidate: RadarrMovieCandidate(title: title.displayName,
                                                                       year: Int(title.year), tmdbID: title.id, imdbID: nil))
                    } else if let ids = enrichment?.details.external_ids,
                              ids.tvdb_id != nil || ids.imdb_id != nil {
                        SonarrAddButton(candidate: SonarrSeriesCandidate(title: title.displayName,
                                                                        year: Int(title.year), tvdbID: ids.tvdb_id,
                                                                        imdbID: ids.imdb_id))
                    }
                }.padding(26)
            }.frame(height: 340).clipShape(RoundedRectangle(cornerRadius: 20))
            Text("Titolo del catalogo esterno").font(.caption).foregroundStyle(LoonaStyle.muted)
            if let overview = enrichment?.details.overview ?? title.overview, !overview.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trama").font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                    Text(overview).font(.system(size: 15)).foregroundStyle(LoonaStyle.muted)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .frame(maxWidth: 820, alignment: .leading)
                }
            }
            if loading { ProgressView() }
            if failed { Text("Impossibile caricare i dettagli TMDB. Verifica la chiave nelle preferenze.").foregroundStyle(LoonaStyle.muted) }
            if let enrichment {
                CatalogShelves(cast: enrichment.cast.map { .tmdb($0) },
                               similar: title.kind == "movie" ? enrichment.similar.map { .tmdb($0) } : [],
                               directed: enrichment.directed.map { .tmdb($0) }, navigate: navigate)
            }
        }
        .task(id: title.id) {
            enrichment = nil
            failed = false
            loading = true
            defer { loading = false }
            do {
                let result = try await TMDBCatalog.enrichment(title, key: key.trimmingCharacters(in: .whitespacesAndNewlines))
                if !Task.isCancelled { enrichment = result }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

struct IMDbTitlePage: View {
    let title: IMDbTitle
    let navigate: (DetailRoute) -> Void
    @State private var trailerURL: URL?
    var body: some View {
        let imdb = IMDbLibrary.shared
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                DetailEyebrow(text: "CATALOGO IMDb")
                Text(title.title).font(.system(size: 40, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Text(title.year).foregroundStyle(LoonaStyle.muted)
                if !title.rating.isEmpty {
                    DetailRating(label: "IMDb", value: title.rating + " / 10", color: .yellow)
                }
                InlineLink("Apri su IMDb ↗", destination: title.link)
                if let trailerURL {
                    InlineLink("Guarda trailer", destination: trailerURL)
                        .font(.system(size: 14, weight: .semibold))
                }
                if ["movie", "tvMovie"].contains(title.type) {
                    RadarrAddButton(candidate: RadarrMovieCandidate(title: title.title,
                                                                   year: Int(title.year), tmdbID: nil, imdbID: title.id))
                } else if ["tvSeries", "tvMiniSeries"].contains(title.type) {
                    SonarrAddButton(candidate: SonarrSeriesCandidate(title: title.title,
                                                                    year: Int(title.year), tvdbID: nil,
                                                                    imdbID: title.id))
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 20))
            CatalogShelves(cast: imdb.cast(title.id).map { .imdb($0) },
                           similar: imdb.similarByGenre(title.id).map { .imdb($0) },
                           directed: imdb.sameDirector(title.id).map { .imdb($0) }, navigate: navigate)
        }
        .task(id: title.id) {
            let kind = ["tvSeries", "tvMiniSeries"].contains(title.type) ? "series" : "movie"
            let result = try? await CinemetaCatalog.shared.title(id: title.id, kind: kind)
            if !Task.isCancelled { trailerURL = result?.trailerURL }
        }
    }
}
