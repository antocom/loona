import SwiftUI
import AppKit

enum DetailRoute: Hashable {
    case media(MediaItem)
    case embyPerson(EmbyPerson)
    case imdbPerson(IMDbPerson)
    case tmdbPerson(TMDBPerson)
    case tmdbTitle(TMDBTitle)
    case imdbTitle(IMDbTitle)
    case cinemaTitle(CinemaTitle)
    case cinemaPerson(CinemaPerson)

    var title: String {
        switch self {
        case .media(let item): return item.title
        case .embyPerson(let person): return person.Name
        case .imdbPerson(let person): return person.name
        case .tmdbPerson(let person): return person.name
        case .tmdbTitle(let title): return title.displayName
        case .imdbTitle(let title): return title.title
        case .cinemaTitle(let title): return title.name
        case .cinemaPerson(let person): return person.name
        }
    }
}

enum CreditSource: Hashable, Identifiable {
    case emby(EmbyPerson)
    case imdb(IMDbPerson)
    case tmdb(TMDBPerson)
    case cinema(CinemaPerson)

    var id: String {
        switch self {
        case .emby(let person): return "emby:" + person.id
        case .imdb(let person): return "imdb:" + person.id
        case .tmdb(let person): return "tmdb:" + String(person.id)
        case .cinema(let person): return "cinema:" + person.id
        }
    }
    var name: String {
        switch self {
        case .emby(let person): return person.Name
        case .imdb(let person): return person.name
        case .tmdb(let person): return person.name
        case .cinema(let person): return person.name
        }
    }
    var role: String {
        switch self {
        case .emby(let person):
            let type = (person.Type ?? "").lowercased().replacingOccurrences(of: " ", with: "")
            let role = (person.Role ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if ["actor", "gueststar", "guest", "voice"].contains(type) {
                return role.isEmpty ? "Cast" : role
            }
            let jobs = [
                "director": "Regia", "writer": "Sceneggiatura", "screenplay": "Sceneggiatura",
                "novel": "Sceneggiatura", "author": "Sceneggiatura", "producer": "Produzione",
                "coproducer": "Produzione", "executiveproducer": "Produzione esecutiva",
                "composer": "Colonna sonora", "music": "Colonna sonora",
                "cinematography": "Fotografia", "directorofphotography": "Fotografia",
                "editor": "Montaggio", "productiondesigner": "Scenografia",
                "artdirector": "Scenografia", "costumedesigner": "Costumi",
                "makeup": "Trucco", "makeupartist": "Trucco", "sound": "Suono",
                "sounddesigner": "Suono", "soundeditor": "Suono", "visualeffects": "Effetti visivi",
                "choreographer": "Coreografia", "creator": "Creazione", "consultant": "Consulenza"
            ]
            if let label = jobs[type] { return label }
            if !role.isEmpty { return role }
            return person.Type ?? ""
        case .imdb(let person):
            switch person.role {
            case "director": return "Regia"
            case "actor", "actress": return "Cast"
            default: return person.role
            }
        case .tmdb(let person): return person.role
        case .cinema(let person): return person.role
        }
    }
    var route: DetailRoute {
        switch self {
        case .emby(let person): return .embyPerson(person)
        case .imdb(let person): return .imdbPerson(person)
        case .tmdb(let person): return .tmdbPerson(person)
        case .cinema(let person): return .cinemaPerson(person)
        }
    }
}

enum SuggestedTitle: Identifiable {
    case library(MediaItem)
    case imdb(IMDbTitle)
    case tmdb(TMDBTitle)
    case cinema(CinemaTitle)

    var id: String {
        switch self {
        case .library(let item): return "library:" + item.id
        case .imdb(let title): return "imdb:" + title.id
        case .tmdb(let title): return "tmdb:" + String(title.id)
        case .cinema(let title): return "cinema:" + title.id
        }
    }
}

@MainActor
final class DetailMetadata: ObservableObject {
    @Published var community: Double?
    @Published var critic: Double?
    @Published var imdbRating: String?
    @Published var externalLogo: URL?
    @Published var links: [EmbyExternalURL] = []
    @Published var cast: [CreditSource] = []
    @Published var similar: [SuggestedTitle] = []
    @Published var directed: [SuggestedTitle] = []
    @Published var loading = false
    @Published var sourceNotice: String?
    private var generation = UUID()

    func load(_ item: MediaItem, store: AppStore, tmdbKey: String) async {
        sourceNotice = nil
        await loadBase(item, store: store)
        guard !Task.isCancelled, item.kind == "Movie" || item.kind == "Series" else { return }
        let current = generation
        loading = true
        defer { if generation == current { loading = false } }
        if !tmdbKey.isEmpty {
            do {
                if let title = try await TMDBCatalog.resolve(item, key: tmdbKey) {
                    let enriched = try await TMDBCatalog.enrichment(title, key: tmdbKey)
                    guard !Task.isCancelled else { return }
                    cast = matchEmbyPeople(enriched.cast.map { .tmdb($0) })
                    similar = enriched.similar.map { .tmdb($0) }
                    if item.kind == "Movie" {
                        directed = enriched.directed.map { .tmdb($0) }
                    }
                    sourceNotice = "Dati del catalogo esterno forniti da TMDB."
                    return
                }
            } catch {
                if Task.isCancelled { return }
            }
        }
        do {
            let catalog = CinemetaCatalog.shared
            guard let title = try await catalog.resolve(item) else {
                if !Task.isCancelled { sourceNotice = "Titolo non identificato nel catalogo esterno." }
                return
            }
            guard !Task.isCancelled else { return }
            var seen = Set<String>()
            let people = (title.director ?? []).map { CinemaPerson(name: $0, role: "Regia") }
                + (title.cast ?? []).map { CinemaPerson(name: $0, role: "Cast") }
            if !people.isEmpty { cast = matchEmbyPeople(people.filter { seen.insert($0.id).inserted }.map { .cinema($0) }) }
            externalLogo = title.logoURL
            sourceNotice = "Catalogo esterno Cinemeta. I suggerimenti simili sono basati sul genere."
            guard ["Movie", "Series"].contains(item.kind) else { return }
            if let suggestions = try? await catalog.similar(to: title), !Task.isCancelled {
                similar = suggestions.map { .cinema($0) }
            }
            guard item.kind == "Movie" else { return }
            let films = await catalog.directed(by: title.director ?? [], excluding: title.id)
            guard !Task.isCancelled else { return }
            directed = films.map { .cinema($0) }
        } catch {
            if !Task.isCancelled {
                sourceNotice = similar.isEmpty
                    ? "Catalogo esterno non raggiungibile. Riprova tra poco o configura TMDB nelle preferenze."
                    : "Dati esterni disponibili dal catalogo IMDb locale."
            }
        }
    }

    private func matchEmbyPeople(_ people: [CreditSource]) -> [CreditSource] {
        let embyPeople = cast.compactMap { person -> EmbyPerson? in
            if case .emby(let value) = person { return value }
            return nil
        }
        func normalized(_ name: String) -> String {
            name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        }
        return people.map { person in
            if let match = embyPeople.first(where: { normalized($0.Name) == normalized(person.name) && $0.PrimaryImageTag != nil }) {
                return .emby(match)
            }
            return person
        }
    }

    private func loadBase(_ item: MediaItem, store: AppStore) async {
        let current = UUID()
        generation = current
        community = item.communityRating
        critic = item.criticRating
        imdbRating = nil
        externalLogo = nil
        links = []
        cast = []
        similar = []
        directed = []
        loading = true
        defer { if generation == current { loading = false } }

        let imdb = IMDbLibrary.shared
        let mapped = imdb.title(id: item.imdbID, name: item.title, year: item.year)
        if let mapped, !mapped.rating.isEmpty { imdbRating = mapped.rating }

        if item.isRemote && store.connected {
            guard let details = try? await store.emby.details(item), generation == current, !Task.isCancelled else { return }
            community = details.CommunityRating ?? community
            critic = details.CriticRating ?? critic
            links = details.ExternalUrls ?? []
            var seenPeople = Set<String>()
            cast = (details.People ?? []).filter { seenPeople.insert($0.id).inserted }.map { .emby($0) }
            if ["Movie", "Series"].contains(item.kind), let mapped {
                similar = imdb.similarByGenre(mapped.id).map { .imdb($0) }
            }
            if item.kind == "Movie", let mapped {
                directed = imdb.sameDirector(mapped.id).map { .imdb($0) }
            }
        } else if let mapped {
            cast = imdb.cast(mapped.id).map { .imdb($0) }
            if item.kind == "Movie" || item.kind == "Series" {
                similar = imdb.similarByGenre(mapped.id).map { .imdb($0) }
            }
            if item.kind == "Movie" || item.kind == "Video" {
                directed = imdb.sameDirector(mapped.id).map { .imdb($0) }
            }
        }
    }
}

struct MediaDetailPage: View {
    @EnvironmentObject var store: AppStore
    let item: MediaItem
    let navigate: (DetailRoute) -> Void
    let play: (Int?, Int?) -> Void
    let openSeason: () -> Void
    let remove: () -> Void
    let delete: () -> Void
    @StateObject private var metadata = DetailMetadata()
    @AppStorage("tmdbAPIKey") private var tmdbKey = ""
    @State private var updatingWatched = false
    @State private var confirmDelete = false
    @State private var trackOptions: EmbyService.TrackOptions?
    @State private var audioChoice: Int?
    @State private var subtitleChoice: Int = -1

    private var isEpisode: Bool { item.kind == "Episode" }
    private var canOpenSeason: Bool {
        guard let id = item.seriesID else { return false }
        return store.remote.contains { $0.kind == "Series" && $0.id == id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if isEpisode {
                episodeLayout
            } else {
                movieLayout
            }
            if !metadata.cast.isEmpty {
                creditShelf(isEpisode ? "Cast dell’episodio" : "Cast e regia")
            }
            if !isEpisode {
                suggestionShelf(item.kind == "Series" ? "Serie simili" : "Film simili", titles: metadata.similar)
                suggestionShelf("Dallo stesso regista", titles: metadata.directed)
            }
            if metadata.loading {
                ProgressView("Caricamento dei dati esterni…")
                    .font(.caption).foregroundStyle(LoonaStyle.muted)
            }
            if let notice = metadata.sourceNotice {
                HStack {
                    Text(notice).font(.caption).foregroundStyle(LoonaStyle.muted)
                    if !tmdbKey.isEmpty || !IMDbLibrary.shared.available {
                        Button("Preferenze") { openLoonaPreferences() }.buttonStyle(.plain)
                            .font(.caption).foregroundStyle(LoonaStyle.accent)
                    }
                }
            }
            if !metadata.links.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Link esterni").font(.headline).foregroundStyle(LoonaStyle.text)
                    HStack(spacing: 14) {
                        ForEach(Array(metadata.links.enumerated()), id: \.offset) { _, entry in
                            if let url = entry.link {
                                InlineLink(entry.Name ?? url.host ?? "Link", destination: url)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .task(id: item.id + "|" + tmdbKey) {
            await metadata.load(item, store: store, tmdbKey: tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .task(id: item.id + "|tracks") {
            guard item.isRemote, ["Movie", "Episode", "Video"].contains(item.kind),
                  let options = try? await store.emby.trackOptions(item.id),
                  !Task.isCancelled else { return }
            trackOptions = options
            let savedAudio = UserDefaults.standard.object(forKey: "audioTrack:\(item.id)") as? Int
            audioChoice = options.audio.first(where: { $0.id == savedAudio })?.id ?? options.defaultAudio
            let savedSubtitle = UserDefaults.standard.object(forKey: "subtitleTrack:\(item.id)") as? Int
            subtitleChoice = options.subtitles.contains(where: { $0.id == savedSubtitle }) ? (savedSubtitle ?? -1) : -1
        }
        .confirmationDialog(
            "Eliminare «\(item.title)»?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Elimina dalla libreria", role: .destructive, action: delete)
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Il file viene rimosso dal server Emby e non si può recuperare.")
        }
    }

    private var audioLabel: String {
        trackOptions?.audio.first(where: { $0.id == audioChoice })?.name ?? "Predefinito"
    }

    private var subtitleLabel: String {
        guard subtitleChoice != -1,
              let track = trackOptions?.subtitles.first(where: { $0.id == subtitleChoice }) else { return "Disattivati" }
        return track.name
    }

    private func startPlayback() {
        if item.isRemote {
            if let audio = audioChoice { UserDefaults.standard.set(audio, forKey: "audioTrack:\(item.id)") }
            if trackOptions != nil { UserDefaults.standard.set(subtitleChoice, forKey: "subtitleTrack:\(item.id)") }
        }
        play(audioChoice, subtitleChoice)
    }

    @ViewBuilder private var trackSelectors: some View {
        let options = trackOptions
        if item.isRemote, let options, options.audio.count > 1 || !options.subtitles.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if options.audio.count > 1 {
                    Menu {
                        Text("Traccia audio")
                        Divider()
                        ForEach(options.audio) { track in
                            Button { audioChoice = track.id } label: {
                                Text((audioChoice == track.id ? "✓ " : "") + track.name)
                            }
                        }
                    } label: {
                        selectorLabel("waveform", "Audio", audioLabel)
                    }.menuStyle(.borderlessButton)
                }
                if !options.subtitles.isEmpty {
                    Menu {
                        Text("Sottotitoli")
                        Divider()
                        Button { subtitleChoice = -1 } label: {
                            Text((subtitleChoice == -1 ? "✓ " : "") + "Disattivati")
                        }
                        ForEach(options.subtitles) { track in
                            Button { subtitleChoice = track.id } label: {
                                Text((subtitleChoice == track.id ? "✓ " : "") + track.name)
                            }
                        }
                    } label: {
                        selectorLabel("captions.bubble", "Sottotitoli", subtitleLabel)
                    }.menuStyle(.borderlessButton)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(LoonaStyle.text)
        }
    }

    private func selectorLabel(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text("\(title): \(value)").lineLimit(1).truncationMode(.tail)
            Image(systemName: "chevron.down").font(.system(size: 9))
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: 250, minHeight: 32, alignment: .leading)
        .background(LoonaStyle.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
    }

    private var movieLayout: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer(minLength: 0)
                DetailEyebrow(text: item.kind == "Movie" ? "FILM" : "VIDEO")
                MediaLogoTitle(item: item, externalLogo: metadata.externalLogo)
                Text(detailSubtitle).font(.system(size: 16, weight: .medium)).foregroundStyle(LoonaStyle.text.opacity(0.85))
                ratingBadges
                actions
                trackSelectors
            }
            .frame(minHeight: 340, alignment: .bottomLeading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let overview = item.overview, !overview.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trama").font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                    Text(overview).font(.system(size: 15)).foregroundStyle(LoonaStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled).frame(maxWidth: 820, alignment: .leading)
                }
            }
        }
    }

    private var episodeLayout: some View {
        VStack(alignment: .leading, spacing: 23) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 18) {
                    episodePreview.frame(minWidth: 340, maxWidth: .infinity)
                    episodeInfo.frame(width: 290)
                }
                VStack(alignment: .leading, spacing: 16) {
                    episodePreview
                    episodeInfo
                }
            }
            episodeNavigation
        }
    }

    private var episodePreview: some View {
        Button(action: startPlayback) {
            ZStack {
                ArtworkView(item: item, backdrop: true)
                LinearGradient(colors: [.clear, LoonaStyle.background.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                Image(systemName: "play.fill").font(.system(size: 23, weight: .bold))
                    .foregroundStyle(LoonaStyle.background).frame(width: 62, height: 62)
                    .background(LoonaStyle.text, in: Circle())
                VStack {
                    Spacer()
                    if let ticks = item.ticks, ticks > 0 {
                        let progress = min(1, max(0, Double(item.position ?? 0) / Double(ticks)))
                        ProgressView(value: progress).tint(LoonaStyle.accent)
                    }
                    HStack {
                        Text((item.position ?? 0) > 0 ? "Riprendi episodio" : "Riproduci episodio")
                        Spacer()
                        if let duration = DetailFormat.duration(item.ticks) { Text(duration) }
                    }.font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                }.padding(16)
            }
        }.buttonStyle(.plain)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 17))
            .accessibilityLabel("Riproduci \(item.title)")
    }

    private var episodeInfo: some View {
        VStack(alignment: .leading, spacing: 12) {
            DetailEyebrow(text: episodeLabel)
            Text(item.title).font(.system(size: 34, weight: .bold)).foregroundStyle(LoonaStyle.text)
            if let series = item.seriesName {
                if canOpenSeason {
                    Button(action: openSeason) { Label(series, systemImage: "tv") }
                        .buttonStyle(.plain).foregroundStyle(LoonaStyle.accent)
                } else {
                    Label(series, systemImage: "tv").foregroundStyle(LoonaStyle.muted)
                }
            }
            if let overview = item.overview, !overview.isEmpty {
                Text(overview).font(.system(size: 15)).foregroundStyle(LoonaStyle.muted)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            ratingBadges
            actions
            trackSelectors
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 17))
    }

    private var episodeLabel: String {
        if let season = item.parentIndex, let episode = item.index {
            return String(format: "S%02d E%02d · EPISODIO", season, episode)
        }
        return "EPISODIO"
    }

    private var detailSubtitle: String {
        [item.subtitle, DetailFormat.duration(item.ticks)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var actions: some View {
        HStack(spacing: 9) {
            Button(action: startPlayback) {
                Label((item.position ?? 0) > 0 && !item.watched ? "Riprendi" : "Riproduci", systemImage: "play.fill")
            }.buttonStyle(LoonaActionStyle(primary: true))
            Button {
                updatingWatched = true
                Task {
                    defer { updatingWatched = false }
                    await store.toggleWatched(item)
                }
            } label: {
                Label(updatingWatched ? "Aggiornamento…" : (item.watched ? "Segna non visto" : "Segna visto"),
                      systemImage: item.watched ? "checkmark.circle.fill" : "checkmark.circle")
            }.buttonStyle(LoonaActionStyle())
                .disabled(updatingWatched)
            Menu {
                if item.isRemote && item.canDownload {
                    Button("Scarica sul Mac") { Task { await store.download(item) } }.disabled(store.busy)
                }
                if item.isRemote {
                    Button("Elimina dalla libreria", role: .destructive) { confirmDelete = true }
                        .disabled(store.busy)
                } else {
                    Button("Rimuovi dalla libreria", role: .destructive, action: remove)
                }
            } label: {
                Image(systemName: "ellipsis").padding(8)
            }.menuStyle(.borderlessButton).fixedSize()
            .disabled(store.busy || updatingWatched)
        }
    }

    @ViewBuilder private var ratingBadges: some View {
        let community = metadata.community.flatMap { (0...10).contains($0) ? $0 : nil }
        let critic = metadata.critic.flatMap { (0...100).contains($0) ? $0 : nil }
        let hasRating = metadata.imdbRating != nil || community != nil || critic != nil
        HStack(spacing: 9) {
            if let rating = metadata.imdbRating {
                DetailRating(label: "IMDb", value: "\(rating) / 10", color: .yellow)
            }
            if let rating = community {
                DetailRating(label: "Community Emby", value: String(format: "%.1f / 10", rating), color: .yellow)
            }
            if let rating = critic {
                DetailRating(label: "Critica Emby", value: String(format: "%.0f%%", rating), color: LoonaStyle.accent)
            }
            if !hasRating {
                DetailRating(label: "Valutazione", value: "n/d", color: LoonaStyle.muted)
            }
        }
    }

    @ViewBuilder private var episodeNavigation: some View {
        let siblings = episodeSiblings
        if let index = siblings.firstIndex(where: { $0.id == item.id }) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Naviga tra gli episodi").font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                HStack(spacing: 12) {
                    if index > 0 { episodeLink(siblings[index - 1], label: "Precedente") }
                    if index + 1 < siblings.count { episodeLink(siblings[index + 1], label: "Successivo") }
                }
                if canOpenSeason {
                    Button(action: openSeason) {
                        Label(item.seasonID == nil ? "Apri serie" : "Tutti gli episodi della stagione", systemImage: "list.bullet")
                    }.buttonStyle(.plain).foregroundStyle(LoonaStyle.accent)
                }
            }
        }
    }

    private var episodeSiblings: [MediaItem] {
        store.remote.filter {
            $0.kind == "Episode" && (item.seasonID != nil
                ? $0.seasonID == item.seasonID
                : $0.seriesID == item.seriesID && $0.parentIndex == item.parentIndex)
        }.sorted { ($0.index ?? Int.max) < ($1.index ?? Int.max) }
    }

    private func episodeLink(_ episode: MediaItem, label: String) -> some View {
        Button { navigate(.media(episode)) } label: {
            HStack(spacing: 12) {
                ArtworkView(item: episode, backdrop: true).frame(width: 108, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 4) {
                    Text(label.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(LoonaStyle.accent)
                    Text(episode.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(LoonaStyle.muted)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
    }

    private func creditShelf(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 15) {
                    ForEach(metadata.cast) { person in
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

    @ViewBuilder private func suggestionShelf(_ title: String, titles: [SuggestedTitle]) -> some View {
        if !titles.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(titles) { suggestion in
                            switch suggestion {
                            case .library(let item):
                                Button { navigate(.media(item)) } label: {
                                    LandscapeTitleCard(item: item).frame(width: 205)
                                }.buttonStyle(.plain)
                            case .imdb(let title):
                                if let local = (store.remote + store.local).first(where: { $0.imdbID == title.id }) {
                                    Button { navigate(.media(local)) } label: {
                                        LandscapeTitleCard(item: local).frame(width: 205)
                                    }.buttonStyle(.plain)
                                } else {
                                    Button { navigate(.imdbTitle(title)) } label: {
                                        ExternalTitleCard(title: title).frame(width: 205)
                                    }.buttonStyle(.plain)
                                }
                            case .tmdb(let title):
                                CatalogTitleButton(title: title, navigate: navigate, landscape: true).frame(width: 205)
                            case .cinema(let title):
                                CinemaTitleButton(title: title, navigate: navigate, landscape: true).frame(width: 205)
                            }
                        }
                    }
                }
            }
        }
    }
}

enum DetailFormat {
    static func duration(_ ticks: Int64?) -> String? {
        guard let ticks, ticks > 0 else { return nil }
        let minutes = Int(ticks / 600_000_000)
        guard minutes > 0 else { return nil }
        return minutes >= 60 ? "\(minutes / 60) h \(String(format: "%02d", minutes % 60)) min" : "\(minutes) min"
    }
}

struct DetailEyebrow: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold)).tracking(1.3)
            .foregroundStyle(LoonaStyle.accent).padding(.horizontal, 10).padding(.vertical, 5)
            .background(LoonaStyle.accent.opacity(0.16), in: Capsule())
    }
}

struct DetailRating: View {
    let label: String
    let value: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(LoonaStyle.muted)
            Text(value).font(.system(size: 17, weight: .bold)).foregroundStyle(color)
        }.padding(.horizontal, 12).padding(.vertical, 8)
            .background(LoonaStyle.surface.opacity(0.94), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct LandscapeTitleCard: View {
    let item: MediaItem
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(item: item, backdrop: true).aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 11))
            Text(item.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text).lineLimit(1)
            Text(item.subtitle).font(.system(size: 12)).foregroundStyle(LoonaStyle.muted).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ExternalTitleCard: View {
    let title: IMDbTitle
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RemoteArtwork(urls: [ArtworkURLs.background(imdbID: title.id), ArtworkURLs.poster(imdbID: title.id)].compactMap { $0 })
                .aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 11))
            Text(title.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(LoonaStyle.text).lineLimit(1)
            Text("\(title.year) · IMDb ↗").font(.system(size: 12)).foregroundStyle(LoonaStyle.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CreditPortrait: View {
    @EnvironmentObject var store: AppStore
    let source: CreditSource
    var onCredit: ((URL?) -> Void)? = nil
    @State private var image: NSImage?

    private var initials: String {
        source.name.split(separator: " ").prefix(2).compactMap(\.first).map { String($0) }.joined()
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: [.indigo.opacity(0.65), LoonaStyle.panel],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                } else {
                    Text(initials).font(.system(size: min(geometry.size.width * 0.30, 48), weight: .semibold))
                        .foregroundStyle(LoonaStyle.text.opacity(0.8))
                }
            }
        }
        .task(id: source.id) {
            image = nil
            onCredit?(nil)
            if case .emby(let person) = source, let id = person.Id, store.connected {
                let key = "\(store.emby.base?.absoluteString ?? "")|person|\(id)|\(person.PrimaryImageTag ?? "")"
                if let cached = ArtworkCache.shared.image(for: key) {
                    image = cached
                    return
                }
                if let data = try? await store.emby.personImageData(id), !Task.isCancelled,
                   let loaded = NSImage(data: data), loaded.isValid {
                    ArtworkCache.shared.store(loaded, for: key)
                    image = loaded
                    return
                }
            }
            if case .tmdb(let person) = source, let url = person.imageURL,
               let loaded = await loadPhoto(url) {
                image = loaded
                return
            }
            if let photo = await PersonPhotoCatalog.shared.photo(named: source.name),
               let url = photo.thumbnail?.source, let loaded = await loadPhoto(url), !Task.isCancelled {
                image = loaded
                onCredit?(photo.content_urls?.desktop.page)
            }
        }
    }

    private func loadPhoto(_ url: URL) async -> NSImage? {
        let key = "personExternal|" + url.absoluteString
        if let cached = ArtworkCache.shared.image(for: key) { return cached }
        guard let (data, response) = try? await URLSession.shared.data(for: ArtworkURLs.request(url)),
              let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
              let loaded = NSImage(data: data), loaded.isValid, !Task.isCancelled else { return nil }
        ArtworkCache.shared.store(loaded, for: key)
        return loaded
    }
}

struct PersonDetailPage: View {
    @EnvironmentObject var store: AppStore
    let source: CreditSource
    let navigate: (DetailRoute) -> Void
    @State private var libraryTitles: [MediaItem] = []
    @State private var imdbTitles: [IMDbTitle] = []
    @State private var tmdbTitles: [TMDBTitle] = []
    @State private var biography: String?
    @State private var photoCredit: URL?
    @AppStorage("tmdbAPIKey") private var tmdbKey = ""
    @State private var filter = "Tutti"
    @State private var loading = false
    @State private var failed = false

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 18, alignment: .top)]

    private func matches(_ type: String) -> Bool {
        switch filter {
        case "Film": return type == "Movie" || type == "movie" || type == "tvMovie"
        case "Serie TV": return type == "Series" || type == "tvSeries" || type == "tvMiniSeries" || type == "tv"
        default: return true
        }
    }

    private var visibleLibrary: [MediaItem] { libraryTitles.filter { matches($0.kind) } }
    private var visibleIMDb: [IMDbTitle] { imdbTitles.filter { matches($0.type) } }
    private var visibleTMDB: [TMDBTitle] { tmdbTitles.filter { matches($0.kind) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .bottom, spacing: 24) {
                CreditPortrait(source: source, onCredit: { photoCredit = $0 }).frame(width: 170, height: 210)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 9) {
                    DetailEyebrow(text: "PERSONA")
                    Text(source.name).font(.system(size: 38, weight: .bold)).foregroundStyle(LoonaStyle.text)
                    if !source.role.isEmpty {
                        Text(source.role).font(.system(size: 16)).foregroundStyle(LoonaStyle.muted)
                    }
                    if case .imdb(let person) = source {
                        InlineLink("Profilo IMDb ↗", destination: person.link).font(.system(size: 14, weight: .medium))
                    }
                    if case .tmdb(let person) = source {
                        InlineLink("Profilo TMDB ↗", destination: person.link).font(.system(size: 14, weight: .medium))
                    }
                    if let photoCredit {
                        InlineLink("Foto · Wikipedia ↗", destination: photoCredit).font(.system(size: 12))
                    }
                }.padding(.bottom, 8)
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [LoonaStyle.panel, LoonaStyle.background],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 20))
            if let biography, !biography.isEmpty {
                Text(biography).font(.system(size: 15)).foregroundStyle(LoonaStyle.muted)
                    .textSelection(.enabled).frame(maxWidth: 850, alignment: .leading)
            }

            HStack {
                Text("Filmografia").font(.system(size: 25, weight: .bold)).foregroundStyle(LoonaStyle.text)
                Spacer()
                Picker("Filtra filmografia", selection: $filter) {
                    ForEach(["Tutti", "Film", "Serie TV"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented).frame(width: 240)
            }
            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(30)
            } else if visibleLibrary.isEmpty && visibleIMDb.isEmpty && visibleTMDB.isEmpty {
                Text(failed ? "Impossibile caricare la filmografia dalla fonte dati." : "Nessun titolo disponibile per questa selezione.")
                    .foregroundStyle(LoonaStyle.muted).padding(.vertical, 16)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                    ForEach(visibleLibrary) { item in
                        Button { navigate(.media(item)) } label: { MediaCard(item: item) }.buttonStyle(.plain)
                    }
                    ForEach(visibleIMDb) { title in
                        if let item = (store.remote + store.local).first(where: { $0.imdbID == title.id }) {
                            Button { navigate(.media(item)) } label: { MediaCard(item: item) }.buttonStyle(.plain)
                        } else {
                            Button { navigate(.imdbTitle(title)) } label: { ExternalTitleCard(title: title) }
                                .buttonStyle(.plain)
                        }
                    }
                    ForEach(visibleTMDB, id: \.self) { title in
                        CatalogTitleButton(title: title, navigate: navigate)
                    }
                }
            }
        }
        .task(id: source.id) {
            libraryTitles = []
            imdbTitles = []
            tmdbTitles = []
            biography = nil
            failed = false
            filter = "Tutti"
            loading = true
            defer { loading = false }
            switch source {
            case .emby(let person):
                let key = tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
                if !key.isEmpty, let match = try? await TMDBCatalog.findPerson(named: person.Name, key: key) {
                    if await loadTMDBPerson(match, key: key) { return }
                }
                guard !Task.isCancelled else { return }
                guard store.connected else { failed = true; return }
                do {
                    let titles = try await store.emby.personFilmography(person)
                    if !Task.isCancelled { libraryTitles = titles }
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            case .imdb(let person):
                imdbTitles = IMDbLibrary.shared.filmography(person.id)
            case .tmdb(let person):
                let key = tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
                if !(await loadTMDBPerson(person, key: key)), !Task.isCancelled { failed = true }
            case .cinema:
                break
            }
        }
    }

    private func loadTMDBPerson(_ person: TMDBPerson, key: String) async -> Bool {
        do {
            let credits = try await TMDBCatalog.credits(person, key: key)
            guard !Task.isCancelled else { return false }
            var seen = Set<String>()
            tmdbTitles = ((credits.cast ?? []) + (credits.crew ?? []))
                .filter { $0.media_type == "movie" || $0.media_type == "tv" }
                .filter { seen.insert($0.kind + ":" + String($0.id)).inserted }
                .sorted { ($0.year, $0.displayName) > ($1.year, $1.displayName) }
            if let profile = try? await TMDBCatalog.person(person, key: key), !Task.isCancelled {
                biography = profile.biography
            }
            return true
        } catch {
            return false
        }
    }
}
