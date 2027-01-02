import SwiftUI
import AVKit

@main
struct LoonaApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        Window("Loona", id: "main") {
            LibraryView().environmentObject(store)
                .frame(minWidth: 850, minHeight: 560)
                .preferredColorScheme(.dark)
                .task { await store.restoreSession() }
                .task {
                    while !Task.isCancelled {
                        await ReleaseUpdates.shared.check()
                        try? await Task.sleep(nanoseconds: 21_600_000_000_000)
                    }
                }
                .task {
                    while !Task.isCancelled {
                        await store.pollHandoff()
                        try? await Task.sleep(nanoseconds: 20_000_000_000)
                    }
                }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task {
                    await ReleaseUpdates.shared.check()
                    if store.connected && store.remote.isEmpty && !store.busy { await store.refresh() }
                }
            }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Importa video…") {
                    NotificationCenter.default.post(name: .openLoonaFiles, object: nil)
                }.keyboardShortcut("i", modifiers: [.command])
                Button("Apri link…") {
                    NotificationCenter.default.post(name: .openLoonaLink, object: nil)
                }.keyboardShortcut("l", modifiers: [.command])
            }
            CommandGroup(replacing: .appSettings) {
                Button("Preferenze…") {
                    NotificationCenter.default.post(name: .openLoonaPreferences, object: nil)
                }.keyboardShortcut(",", modifiers: [.command])
            }
            CommandGroup(after: .textEditing) {
                Button("Cerca nella libreria") {
                    NotificationCenter.default.post(name: .focusLoonaSearch, object: nil)
                }.keyboardShortcut("k", modifiers: [.command])
            }
        }
    }
}

extension Notification.Name {
    static let focusLoonaSearch = Notification.Name("LoonaFocusSearch")
    static let openLoonaPreferences = Notification.Name("LoonaOpenPreferences")
    static let openLoonaFiles = Notification.Name("LoonaOpenFiles")
    static let openLoonaLink = Notification.Name("LoonaOpenLink")
    static let openLoonaWeb = Notification.Name("LoonaOpenWeb")
}

enum UtilityPage: Hashable {
    case welcome, preferences, connection, files, imdbFolder
    case web(URL)

    var title: String {
        switch self {
        case .welcome: return "Benvenuto"
        case .preferences: return "Preferenze"
        case .connection: return "Server Emby"
        case .files: return "Importa video"
        case .imdbFolder: return "Importa catalogo IMDb"
        case .web(let url): return url.host ?? "Pagina web"
        }
    }
}

enum LibrarySection: String, CaseIterable, Identifiable {
    case home = "Home"
    case movies = "Film"
    case series = "Serie TV"
    case local = "Video locali"
    case continueWatching = "Continua a guardare"
    case watched = "Già visti"
    var id: String { rawValue }
    static let browse: [Self] = [.home, .movies, .series, .local]
    static let activity: [Self] = [.continueWatching, .watched]
    var icon: String {
        switch self {
        case .home: return "house"
        case .movies: return "film"
        case .series: return "tv"
        case .local: return "folder"
        case .continueWatching: return "clock"
        case .watched: return "checkmark.circle"
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var themePlayer = SeriesThemePlayer()
    @ObservedObject private var updates = ReleaseUpdates.shared
    @AppStorage("seriesThemeEnabled") private var themeEnabled = true
    @AppStorage("seriesThemeVolume") private var themeVolume = 0.6
    @AppStorage("navigationLayout") private var layoutRaw = NavigationLayout.top.rawValue
    @AppStorage("hasChosenNavigationLayout") private var hasChosen = false
    @State private var welcomeLayout: NavigationLayout = .top
    @State private var utilityPages: [UtilityPage] = []
    @State private var section: LibrarySection = .home
    @State private var path: [MediaItem] = []
    @State private var activeSeasonID: String?
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var showingPlayer = false
    @State private var showingLinkSheet = false
    @State private var dismissedHandoff: Date?
    @State private var startingPlayback = false
    @State private var playbackTask: Task<Void, Never>?
    @State private var detailRoutes: [DetailRoute] = []
    private var layout: NavigationLayout { NavigationLayout(rawValue: layoutRaw) ?? .top }
    private var all: [MediaItem] { store.local + store.remote }
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var workspaceBackdrop: MediaItem? {
        guard utilityPages.isEmpty else { return nil }
        if case .media(let item) = detailRoutes.last, ["Movie", "Series", "Video"].contains(item.kind) {
            return currentItem(item)
        }
        if detailRoutes.isEmpty, query.isEmpty, let item = path.last, item.kind == "Series" {
            return item
        }
        return nil
    }

    private func collection(_ section: LibrarySection) -> [MediaItem] {
        let items: [MediaItem]
        switch section {
        case .home: items = all.filter { !$0.isContainer || $0.kind == "Series" }
        case .movies: items = all.filter { $0.kind == "Movie" }
        case .series: items = store.remote.filter { $0.kind == "Series" }
        case .local: items = store.local
        case .watched: items = all.filter { $0.watched && !$0.isContainer }
        case .continueWatching: items = all.filter { ($0.position ?? 0) > 0 && !$0.watched && !$0.isContainer }
        }
        return LibraryCatalog.alphabetical(items)
    }

    private var visibleItems: [MediaItem] {
        if !query.isEmpty {
            return LibraryCatalog.alphabetical(all.filter {
                $0.kind != "Season" && ($0.title.localizedCaseInsensitiveContains(query)
                    || ($0.seriesName?.localizedCaseInsensitiveContains(query) ?? false))
            })
        }
        if let parent = path.last { return LibraryCatalog.children(of: parent, in: store.remote) }
        return collection(section)
    }

    private var featured: MediaItem? {
        collection(.continueWatching).first ?? collection(.movies).first
            ?? collection(.series).first ?? store.local.first
    }

    private var themeSeriesID: String? {
        guard themeEnabled, store.connected, !showingPlayer, !startingPlayback,
              store.player == nil, utilityPages.isEmpty, query.isEmpty else { return nil }
        if let route = detailRoutes.last {
            if case .media(let item) = route, item.kind == "Series", item.isRemote { return item.id }
            return nil
        }
        guard let item = path.last, item.kind == "Series", item.isRemote else { return nil }
        return item.id
    }

    private func go(_ destination: LibrarySection) {
        utilityPages = []
        section = destination
        path = []
        detailRoutes = []
        activeSeasonID = nil
        search = ""
        searchFocused = false
    }

    private func showUtility(_ page: UtilityPage) {
        guard !showingPlayer, utilityPages.last != page else { return }
        utilityPages.append(page)
        searchFocused = false
    }

    private func closeUtility() {
        if !utilityPages.isEmpty { utilityPages.removeLast() }
    }

    private func open(_ item: MediaItem) {
        if item.isContainer {
            if !detailRoutes.isEmpty {
                push(.media(item))
                return
            }
            activeSeasonID = nil
            if !query.isEmpty {
                go(.series)
                path = [item]
            } else {
                path.append(item)
            }
        } else {
            push(.media(item))
        }
    }

    private func push(_ route: DetailRoute) {
        if case .media(let item) = route, item.kind == "Series" { activeSeasonID = nil }
        detailRoutes.append(route)
        searchFocused = false
    }

    private func currentItem(_ item: MediaItem) -> MediaItem {
        (item.isRemote ? store.remote : store.local).first { $0.id == item.id } ?? item
    }

    private func openSeason(for episode: MediaItem) {
        guard let series = store.remote.first(where: { $0.kind == "Series" && $0.id == episode.seriesID }) else { return }
        push(.media(series))
        activeSeasonID = episode.seasonID
    }

    private func play(_ item: MediaItem, audioIndex: Int? = nil, subtitleIndex: Int? = nil) {
        guard !showingPlayer else { return }
        startingPlayback = true
        themePlayer.stop()
        showingPlayer = true
        playbackTask = Task {
            defer { startingPlayback = false }
            await store.play(item, audioIndex: audioIndex, subtitleIndex: subtitleIndex)
        }
    }

    private func closePlayer() {
        playbackTask?.cancel()
        playbackTask = nil
        store.stop()
        startingPlayback = false
        showingPlayer = false
    }

    private func retryPlayer() {
        guard showingPlayer, var item = store.playingItem else { return }
        if store.playbackTime > 0 {
            item.position = Int64(store.playbackTime * 10_000_000)
            item.watched = false
        }
        playbackTask?.cancel()
        playbackTask = Task {
            await store.play(item, forceTranscode: item.isRemote,
                             audioIndex: store.selectedAudioIndex,
                             subtitleIndex: store.selectedSubtitleIndex)
        }
    }

    var body: some View {
        Group {
            if showingPlayer {
                PlayerScreen(close: closePlayer, retry: retryPlayer).environmentObject(store)
            } else if layout == .top {
                VStack(spacing: 0) {
                    topNavigation
                    workspace
                }
            } else {
                HStack(spacing: 0) {
                    sideNavigation
                    workspace
                }
            }
        }
        .background(LoonaStyle.background)
        .ignoresSafeArea(.container, edges: .top)
        .task(id: themeSeriesID) {
            if let seriesID = themeSeriesID {
                await themePlayer.start(seriesID: seriesID, service: store.emby, volume: themeVolume)
            } else {
                themePlayer.stop()
            }
        }
        .onChange(of: themeVolume) { themePlayer.setVolume($0) }
        .onDisappear { themePlayer.stop() }
        .overlay(alignment: .bottom) {
            if let notice = store.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(LoonaStyle.text)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(LoonaStyle.surface, in: Capsule())
                    .padding(16).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if updates.shouldShow, let release = updates.available, !showingPlayer {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(LoonaStyle.accent)
                    Text("Loona \(release.version) disponibile").foregroundStyle(LoonaStyle.text)
                    Button("Aggiorna") { Task { await updates.installAvailableUpdate() } }
                    Button("Dettagli") { showUtility(.web(release.page)); updates.dismiss() }
                    Button { updates.dismiss() } label: { Image(systemName: "xmark") }
                        .help("Chiudi avviso")
                }
                .buttonStyle(LoonaActionStyle())
                .padding(12)
                .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                .padding(16)
            }
        }
        .task(id: store.notice) {
            guard let notice = store.notice else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled, store.notice == notice { store.notice = nil }
        }
        .onAppear {
            if !hasChosen && utilityPages.isEmpty {
                welcomeLayout = layout
                utilityPages = [.welcome]
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .focusLoonaSearch)) { _ in searchFocused = true }
        .onReceive(NotificationCenter.default.publisher(for: .openLoonaPreferences)) { _ in showUtility(.preferences) }
        .onReceive(NotificationCenter.default.publisher(for: .openLoonaFiles)) { _ in showUtility(.files) }
        .onReceive(NotificationCenter.default.publisher(for: .openLoonaLink)) { _ in
            if !showingPlayer { showingLinkSheet = true }
        }
        .sheet(isPresented: $showingLinkSheet) {
            OpenLinkSheet { url in play(DirectLink.item(for: url)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLoonaWeb)) { note in
            if let url = note.object as? URL { showUtility(.web(url)) }
        }
        .onChange(of: search) { value in
            if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { detailRoutes = [] }
        }
        .onChange(of: store.connected) { connected in
            if !connected { detailRoutes = [] }
        }
        .overlay {
            if updates.updating || updates.updateError != nil {
                UpdateProgressOverlay()
            }
        }
        .overlay(alignment: .top) {
            if let error = store.error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(error).fixedSize(horizontal: false, vertical: true)
                    Button("Chiudi") { store.error = nil }.buttonStyle(.plain)
                }
                .padding(14).background(LoonaStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                .padding(12)
            }
        }
    }

    private var topNavigation: some View {
        HStack(spacing: 12) {
            HStack(spacing: 9) {
                LoonaMark(size: 32)
                Text("Loona").font(.system(size: 23, weight: .heavy))
                    .foregroundStyle(LoonaStyle.wordmarkGradient)
            }
            .padding(.trailing, 10)
            HStack(spacing: 4) {
                ForEach(LibrarySection.browse) { entry in
                    Button { go(entry) } label: {
                        Text(entry.rawValue).font(.system(size: 14.5, weight: section == entry ? .bold : .medium))
                            .foregroundStyle(section == entry ? LoonaStyle.text : LoonaStyle.muted)
                            .padding(.horizontal, 15).padding(.vertical, 9)
                            .background(section == entry
                                        ? AnyShapeStyle(LinearGradient(colors: [LoonaStyle.accent.opacity(0.30), LoonaStyle.accent.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                                        : AnyShapeStyle(Color.clear), in: Capsule())
                            .overlay(Capsule().strokeBorder(section == entry ? LoonaStyle.accent.opacity(0.45) : .clear))
                            .shadow(color: section == entry ? LoonaStyle.accent.opacity(0.25) : .clear, radius: 12, x: 0, y: 4)
                    }.buttonStyle(.plain)
                }
                Menu {
                    ForEach(LibrarySection.activity) { entry in
                        Button { go(entry) } label: { Label(entry.rawValue, systemImage: entry.icon) }
                    }
                } label: {
                    Text("Attività").font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(LibrarySection.activity.contains(section) ? LoonaStyle.accent : LoonaStyle.muted)
                        .padding(.horizontal, 12).padding(.vertical, 9)
                }.menuStyle(.borderlessButton).fixedSize()
            }
            Spacer(minLength: 4)
            searchField
            serverButton(compact: true)
            linkButton
            preferencesButton
            Text("v\(LoonaVersionInfo.current)")
                .font(.system(size: 10)).foregroundStyle(LoonaStyle.muted)
        }
        .padding(.leading, 80).padding(.trailing, 22)
        .frame(height: 64)
        .background(LinearGradient(colors: [Color(red: 0.075, green: 0.086, blue: 0.17), LoonaStyle.panel], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .bottom) { Rectangle().fill(LoonaStyle.line).frame(height: 1) }
    }

    private var sideNavigation: some View {
        VStack(alignment: layout == .compact ? .center : .leading, spacing: 0) {
            if layout == .sidebar {
                HStack(spacing: 10) {
                    LoonaMark()
                    Text("Loona").font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(LoonaStyle.wordmarkGradient)
                }.padding(.horizontal, 22).padding(.bottom, 28)
                sideGroup("ESPLORA", entries: LibrarySection.browse)
                Rectangle().fill(LoonaStyle.line).frame(height: 1).padding(.horizontal, 20).padding(.vertical, 14)
                sideGroup("ATTIVITÀ", entries: LibrarySection.activity)
            } else {
                LoonaMark(size: 34).padding(.bottom, 26)
                ForEach(LibrarySection.allCases) { entry in
                    sideItem(entry).padding(.bottom, 6)
                }
            }
            Spacer(minLength: 16)
            if layout == .sidebar {
                serverButton(compact: false).padding(.horizontal, 12)
                linkButton.padding(.horizontal, 22).padding(.top, 12)
                preferencesButton.padding(.horizontal, 22).padding(.top, 12)
            } else {
                serverButton(compact: true).padding(.bottom, 14)
                linkButton.padding(.bottom, 14)
                preferencesButton
            }
            Text("v\(LoonaVersionInfo.current)")
                .font(.system(size: 10)).foregroundStyle(LoonaStyle.muted)
                .padding(.top, 10)
                .padding(.horizontal, layout == .sidebar ? 22 : 0)
                .help("Versione di Loona")
        }
        .padding(.top, 52).padding(.bottom, 18)
        .frame(width: layout == .sidebar ? 224 : 70)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(LinearGradient(colors: [LoonaStyle.panel, Color(red: 0.035, green: 0.04, blue: 0.085)], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .trailing) { Rectangle().fill(LoonaStyle.line).frame(width: 1) }
    }

    private func sideGroup(_ title: String, entries: [LibrarySection]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 10, weight: .bold)).tracking(1.5)
                .foregroundStyle(LoonaStyle.muted).padding(.horizontal, 22).padding(.bottom, 5)
            ForEach(entries) { sideItem($0) }
        }
    }

    private func sideItem(_ entry: LibrarySection) -> some View {
        Button { go(entry) } label: {
            HStack(spacing: 12) {
                Image(systemName: entry.icon).font(.system(size: 19, weight: .medium)).frame(width: 22)
                if layout == .sidebar {
                    Text(entry.rawValue).font(.system(size: 15, weight: section == entry ? .semibold : .medium))
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(section == entry ? LoonaStyle.text : LoonaStyle.muted)
            .padding(.horizontal, layout == .sidebar ? 13 : 10)
            .frame(width: layout == .sidebar ? 198 : 46, height: 42, alignment: layout == .sidebar ? .leading : .center)
            .background(section == entry
                        ? AnyShapeStyle(LinearGradient(colors: [LoonaStyle.accent.opacity(0.28), LoonaStyle.accent.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(section == entry ? LoonaStyle.accent.opacity(0.45) : .clear))
            .shadow(color: section == entry ? LoonaStyle.accent.opacity(0.22) : .clear, radius: 12, x: 0, y: 4)
            .overlay(alignment: .leading) {
                if section == entry && layout == .sidebar {
                    Capsule().fill(LinearGradient(colors: [LoonaStyle.accentSoft, LoonaStyle.accent], startPoint: .top, endPoint: .bottom))
                        .frame(width: 3, height: 20).offset(x: -6)
                        .shadow(color: LoonaStyle.accent.opacity(0.8), radius: 6)
                }
            }
        }.buttonStyle(.plain).help(entry.rawValue).accessibilityLabel(entry.rawValue)
            .padding(.horizontal, layout == .sidebar ? 12 : 0)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(LoonaStyle.muted)
            TextField("Cerca titoli…", text: $search)
                .textFieldStyle(.plain).focused($searchFocused)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
            } else {
                Text("⌘ K").font(.system(size: 11)).foregroundStyle(LoonaStyle.muted)
            }
        }
        .padding(.horizontal, 12).frame(width: layout == .top ? 175 : 210, height: 36)
        .background(LinearGradient(colors: [LoonaStyle.surface.opacity(0.95), LoonaStyle.panel.opacity(0.95)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(searchFocused ? LoonaStyle.accent.opacity(0.6) : LoonaStyle.line))
        .shadow(color: searchFocused ? LoonaStyle.accent.opacity(0.22) : .clear, radius: 12)
    }

    private func serverButton(compact: Bool) -> some View {
        Button { showUtility(.connection) } label: {
            HStack(spacing: 9) {
                Image(systemName: "server.rack").font(.system(size: 17)).foregroundStyle(LoonaStyle.accent)
                if !compact {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Server Emby").font(.system(size: 13, weight: .semibold)).foregroundStyle(LoonaStyle.text)
                        HStack(spacing: 5) {
                            Circle().fill(store.connected ? LoonaStyle.mint : LoonaStyle.muted).frame(width: 6, height: 6)
                            Text(store.connected ? "Connesso" : "Non connesso").font(.system(size: 11)).foregroundStyle(LoonaStyle.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(compact ? 9 : 12)
            .background(LinearGradient(colors: [LoonaStyle.surfaceHigh.opacity(0.9), LoonaStyle.surface.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(LoonaStyle.line))
        }.buttonStyle(.plain).help("Gestisci server Emby").accessibilityLabel("Gestisci server Emby")
    }

    private var linkButton: some View {
        Button { showingLinkSheet = true } label: {
            Image(systemName: "link").font(.system(size: 16)).foregroundStyle(LoonaStyle.text)
                .frame(width: 35, height: 35)
                .background(LoonaStyle.surface.opacity(0.9), in: Circle())
                .overlay(Circle().strokeBorder(LoonaStyle.line))
        }.buttonStyle(.plain).help("Apri link").accessibilityLabel("Apri link")
    }

    private var preferencesButton: some View {
        Button { openLoonaPreferences() } label: {
            Image(systemName: "gearshape").font(.system(size: 16)).foregroundStyle(LoonaStyle.text)
                .frame(width: 35, height: 35)
                .background(LoonaStyle.surface.opacity(0.9), in: Circle())
                .overlay(Circle().strokeBorder(LoonaStyle.line))
        }.buttonStyle(.plain).help("Preferenze").accessibilityLabel("Preferenze")
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            if layout != .top {
                HStack {
                    Text(detailRoutes.last?.title ?? (query.isEmpty ? (path.last?.title ?? section.rawValue) : "Ricerca"))
                        .font(.system(size: 18, weight: .semibold)).foregroundStyle(LoonaStyle.text)
                    Spacer()
                    searchField
                }.padding(.horizontal, 24).frame(height: 58)
                    .background(LinearGradient(colors: [LoonaStyle.panel.opacity(0.85), LoonaStyle.panel.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                    .overlay(alignment: .bottom) { Rectangle().fill(LoonaStyle.line).frame(height: 1) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if let page = utilityPages.last {
                        utilityHeader(page).padding(.horizontal, 24)
                        utilityContent(page).padding(.horizontal, 24)
                    } else if let route = detailRoutes.last {
                        detailBreadcrumbs.padding(.horizontal, 24)
                        switch route {
                        case .media(let original):
                            let item = currentItem(original)
                            if item.kind == "Series" && item.isContainer {
                                seriesContent(item)
                            } else if item.kind == "Season" && item.isContainer {
                                collectionGrid(title: item.title, items: LibraryCatalog.children(of: item, in: store.remote))
                            } else {
                                MediaDetailPage(item: item, navigate: push,
                                    play: { audio, subtitle in
                                        play(item, audioIndex: audio, subtitleIndex: subtitle)
                                    },
                                    openSeason: { openSeason(for: item) },
                                    remove: {
                                        store.removeLocal(item)
                                        if !detailRoutes.isEmpty { detailRoutes.removeLast() }
                                    },
                                    delete: {
                                        Task {
                                            if await store.deleteRemote(item), !detailRoutes.isEmpty {
                                                detailRoutes.removeLast()
                                            }
                                        }
                                    })
                            }
                        case .embyPerson(let person):
                            PersonDetailPage(source: .emby(person), navigate: push).padding(.horizontal, 24)
                        case .imdbPerson(let person):
                            PersonDetailPage(source: .imdb(person), navigate: push).padding(.horizontal, 24)
                        case .tmdbPerson(let person):
                            PersonDetailPage(source: .tmdb(person), navigate: push).padding(.horizontal, 24)
                        case .tmdbTitle(let title):
                            TMDBTitlePage(title: title, navigate: push).padding(.horizontal, 24)
                        case .imdbTitle(let title):
                            IMDbTitlePage(title: title, navigate: push).padding(.horizontal, 24)
                        case .cinemaTitle(let title):
                            CinemaTitlePage(title: title, navigate: push)
                        case .cinemaPerson(let person):
                            CinemaPersonPage(person: person, navigate: push).padding(.horizontal, 24)
                        }
                    } else if !query.isEmpty {
                        collectionGrid(title: "Risultati di ricerca", items: visibleItems).padding(.horizontal, 24)
                    } else if section == .home && path.isEmpty {
                        homeContent
                    } else {
                        if !path.isEmpty {
                            breadcrumbs.padding(.horizontal, 24)
                        }
                        if let series = path.last, series.kind == "Series" {
                            seriesContent(series)
                        } else {
                            collectionGrid(title: path.last?.title ?? section.rawValue, items: visibleItems).padding(.horizontal, 24)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .background(alignment: .top) {
                    if let item = workspaceBackdrop { DetailBackdrop(item: item) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.055, green: 0.062, blue: 0.125), LoonaStyle.background], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .topTrailing) {
            if store.busy { ProgressView().controlSize(.small).padding(10) }
        }
    }

    private func utilityHeader(_ page: UtilityPage) -> some View {
        HStack(spacing: 10) {
            if page != .welcome {
                Button { closeUtility() } label: { Label("Indietro", systemImage: "chevron.left") }
                    .buttonStyle(.plain).foregroundStyle(LoonaStyle.accent)
            }
            Text(page.title).font(.system(size: 30, weight: .bold)).foregroundStyle(LoonaStyle.text)
        }
    }

    @ViewBuilder private func utilityContent(_ page: UtilityPage) -> some View {
        switch page {
        case .welcome:
            WelcomeLayoutView(layout: $welcomeLayout) {
                layoutRaw = welcomeLayout.rawValue
                hasChosen = true
                utilityPages = []
            }
        case .preferences:
            LoonaPreferences { showUtility(.imdbFolder) }
        case .connection:
            ConnectionView { closeUtility() }.environmentObject(store)
        case .files:
            InlineFileBrowser(foldersOnly: false) { urls in
                store.importFiles(urls)
                closeUtility()
            }
        case .imdbFolder:
            InlineFileBrowser(foldersOnly: true) { urls in
                if let folder = urls.first { IMDbLibrary.shared.importFolder(folder) }
                closeUtility()
            }
        case .web(let url):
            InlineWebPage(url: url).frame(height: 620)
        }
    }

    private var detailBreadcrumbs: some View {
        HStack(spacing: 8) {
            Button {
                if !detailRoutes.isEmpty { detailRoutes.removeLast() }
            } label: { Label("Indietro", systemImage: "chevron.left") }
                .buttonStyle(.plain)
            Button(section.rawValue) { go(section) }.buttonStyle(.plain)
            ForEach(Array(detailRoutes.enumerated()), id: \.offset) { index, route in
                Image(systemName: "chevron.right").font(.system(size: 10))
                if index == detailRoutes.count - 1 {
                    Text(route.title).foregroundStyle(LoonaStyle.muted).lineLimit(1)
                } else {
                    Button(route.title) { detailRoutes = Array(detailRoutes.prefix(index + 1)) }.buttonStyle(.plain)
                }
            }
        }.font(.system(size: 13, weight: .medium)).foregroundStyle(LoonaStyle.accent)
    }

    private var breadcrumbs: some View {
        HStack(spacing: 8) {
            Button { path = [] } label: { Text(section.rawValue) }.buttonStyle(.plain)
            ForEach(Array(path.enumerated()), id: \.element.id) { index, item in
                Image(systemName: "chevron.right").font(.system(size: 10))
                if index == path.count - 1 {
                    Text(item.title).foregroundStyle(LoonaStyle.muted)
                } else {
                    Button(item.title) { path = Array(path.prefix(index + 1)) }.buttonStyle(.plain)
                }
            }
        }.font(.system(size: 13, weight: .medium)).foregroundStyle(LoonaStyle.accent)
    }

    private var homeContent: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let handoff = store.remoteHandoff, dismissedHandoff != handoff.updatedAt {
                handoffBanner(handoff)
            }
            if let item = featured {
                if layout == .compact {
                    HStack(alignment: .top, spacing: 16) {
                        banner(item)
                        resumePanel.frame(width: 260)
                    }
                } else { banner(item) }
                if layout != .compact {
                    shelf(.continueWatching)
                }
                recentShelf("Ultimi film aggiunti", kind: "Movie")
                recentShelf("Ultime serie aggiunte", kind: "Series")
                shelf(.movies)
                shelf(.series)
                shelf(.local)
            } else {
                emptyLibrary
            }
        }
    }

    private func banner(_ item: MediaItem) -> some View {
        FeatureBanner(item: item, open: { open(item) }, play: { play(item) }, edgeToEdge: true)
    }

    private func handoffBanner(_ state: HandoffState) -> some View {
        let label = [state.title, state.subtitle].filter { !$0.isEmpty }.joined(separator: " · ")
        let when = state.duration > 0 ? "\(state.positionLabel) / \(HandoffIdentity.clock(state.duration))" : state.positionLabel
        return HStack(spacing: 14) {
            Image(systemName: state.playing ? "cast" : "pause.circle")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(LoonaStyle.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.playing ? "In riproduzione su \(state.deviceName)" : "In pausa su \(state.deviceName)")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(LoonaStyle.muted)
                Text(label).font(.system(size: 15, weight: .bold)).foregroundStyle(LoonaStyle.text).lineLimit(1)
                Text(when).font(.system(size: 12)).foregroundStyle(LoonaStyle.muted)
            }
            Spacer(minLength: 8)
            Button("Chiudi") { dismissedHandoff = state.updatedAt }.buttonStyle(LoonaActionStyle())
            Button("Riprendi qui") { resumeHandoff(state) }.buttonStyle(LoonaActionStyle(primary: true))
        }
        .padding(14)
        .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(LoonaStyle.accent.opacity(0.35)))
        .padding(.horizontal, 24)
    }

    private func resumeHandoff(_ state: HandoffState) {
        dismissedHandoff = state.updatedAt
        store.remoteHandoff = nil
        Task {
            var target = store.remote.first { $0.id == state.itemID }
            if target == nil { target = try? await store.emby.item(id: state.itemID) }
            if var item = target {
                item.position = Int64(state.position * 10_000_000)
                item.watched = false
                play(item)
            } else {
                store.notice = "Titolo non disponibile sulla tua libreria."
            }
        }
    }

    private var resumePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Continua a guardare").font(.system(size: 17, weight: .bold)).foregroundStyle(LoonaStyle.text)
            let items = collection(.continueWatching)
            if items.isEmpty {
                Text("I titoli che inizi a guardare appariranno qui.")
                    .font(.system(size: 13)).foregroundStyle(LoonaStyle.muted)
            } else {
                ForEach(items.prefix(3)) { item in
                    Button { play(item) } label: { ResumeRow(item: item) }.buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }.padding(16).frame(maxHeight: .infinity, alignment: .topLeading)
            .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder private func shelf(_ destination: LibrarySection) -> some View {
        let items = collection(destination)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(destination.rawValue).font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                    Spacer()
                    Button { go(destination) } label: {
                        Label("Mostra tutti", systemImage: "chevron.right").labelStyle(.titleAndIcon)
                    }.buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).foregroundStyle(LoonaStyle.accent)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(items.prefix(30)) { item in
                            if destination == .continueWatching {
                                Button { play(item) } label: { ResumeRow(item: item) }
                                    .buttonStyle(.plain).frame(width: 235, alignment: .leading)
                            } else {
                                Button { open(item) } label: { MediaCard(item: item) }
                                    .buttonStyle(.plain).frame(width: 155)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private func seriesContent(_ series: MediaItem) -> some View {
        let children = LibraryCatalog.children(of: series, in: store.remote)
        let seasons = children.filter { $0.kind == "Season" }
        let season = seasons.first { $0.id == activeSeasonID } ?? seasons.first
        let episodes = season.map { LibraryCatalog.children(of: $0, in: store.remote) } ?? children
        let allEpisodes = store.remote.filter { $0.kind == "Episode" && $0.seriesID == series.id }
            .sorted {
                if $0.parentIndex != $1.parentIndex { return ($0.parentIndex ?? Int.max) < ($1.parentIndex ?? Int.max) }
                return ($0.index ?? Int.max) < ($1.index ?? Int.max)
            }
        let next = allEpisodes.first { ($0.position ?? 0) > 0 && !$0.watched }
            ?? allEpisodes.first { !$0.watched } ?? allEpisodes.first
        return VStack(alignment: .leading, spacing: 18) {
            FeatureBanner(item: series, play: { if let next { play(next) } },
                          seriesEpisodes: true, canPlay: next != nil, immersive: true)
            Text("Episodi").font(.system(size: 26, weight: .bold)).foregroundStyle(LoonaStyle.text)
            if !seasons.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasons) { entry in
                            Button { activeSeasonID = entry.id } label: {
                                Text(entry.index.map { $0 == 0 ? "Speciali" : "Stagione \($0)" } ?? entry.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(season?.id == entry.id ? LoonaStyle.accent : LoonaStyle.muted)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(season?.id == entry.id ? LoonaStyle.accent.opacity(0.16) : LoonaStyle.surface,
                                                in: RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            if episodes.isEmpty {
                Text("Nessun episodio disponibile.").foregroundStyle(LoonaStyle.muted)
            }
            ForEach(episodes) { episode in
                HStack(spacing: 14) {
                    Button { push(.media(episode)) } label: { EpisodeRow(item: episode) }.buttonStyle(.plain)
                    Button { play(episode) } label: {
                        Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(LoonaStyle.accent).frame(width: 34, height: 34)
                            .background(LoonaStyle.accent.opacity(0.15), in: Circle())
                    }.buttonStyle(.plain).help("Riproduci episodio")
                }
                .padding(12).background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 15))
            }
        }
        .padding(.horizontal, 24)
    }

    private func collectionGrid(title: String, items: [MediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title).font(.system(size: 30, weight: .bold)).foregroundStyle(LoonaStyle.text)
            Text("\(items.count) elementi").font(.system(size: 14)).foregroundStyle(LoonaStyle.muted)
            if items.isEmpty {
                if !query.isEmpty {
                    Text("Nessun risultato per questa ricerca.").foregroundStyle(LoonaStyle.muted)
                } else if section == .home || section == .local {
                    emptyLibrary
                } else {
                    Text("Nessun elemento in questa sezione.").foregroundStyle(LoonaStyle.muted)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 145, maximum: 210), spacing: 18)],
                          alignment: .leading, spacing: 22) {
                    ForEach(items) { item in
                        Button { open(item) } label: { MediaCard(item: item) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var emptyLibrary: some View {
        VStack(alignment: .leading, spacing: 14) {
            LoonaMark(size: 48)
            Text("La tua libreria inizia qui").font(.system(size: 26, weight: .bold)).foregroundStyle(LoonaStyle.text)
            Text("Collega Emby o importa i video dal Mac per iniziare.")
                .foregroundStyle(LoonaStyle.muted)
            HStack {
                Button("Collega Emby") { showUtility(.connection) }.buttonStyle(LoonaActionStyle(primary: true))
                Button("Importa video") { showUtility(.files) }.buttonStyle(LoonaActionStyle())
            }
        }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder private func recentShelf(_ title: String, kind: String) -> some View {
        let items = store.remote
            .filter { $0.kind == kind }
            .sorted { ($0.dateCreated ?? .distantPast) > ($1.dateCreated ?? .distantPast) }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                Text(title).font(.system(size: 23, weight: .bold)).foregroundStyle(LoonaStyle.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        ForEach(items.prefix(30)) { item in
                            Button { open(item) } label: { MediaCard(item: item) }
                                .buttonStyle(.plain).frame(width: 155)
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
        }
    }
}

private struct OpenLinkSheet: View {
    @Environment(\.dismiss) private var dismiss
    let open: (URL) -> Void
    @State private var text = ""
    @State private var error: String?
    @State private var recent: [String] = DirectLink.recent()

    private func submit(_ value: String) {
        let input = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = DirectLink.parse(input) else {
            error = "Inserisci un link HTTP o HTTPS valido."
            return
        }
        recent = DirectLink.remember(input)
        open(url)
        dismiss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Apri link").font(.title2.bold()).foregroundStyle(LoonaStyle.text)
            Text("Incolla un link video diretto HTTP o HTTPS (per esempio MP4, HLS o WebDAV).")
                .font(.callout).foregroundStyle(LoonaStyle.muted)
            TextField("https://esempio/video.mp4", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit { submit(text) }
            if let error {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
            if !recent.isEmpty {
                Text("Link recenti").font(.caption).foregroundStyle(LoonaStyle.muted)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(recent, id: \.self) { entry in
                        Button { submit(entry) } label: {
                            Label(entry, systemImage: "link").lineLimit(1)
                        }.buttonStyle(.plain).foregroundStyle(LoonaStyle.accent)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Annulla") { dismiss() }.buttonStyle(LoonaActionStyle())
                Button("Apri") { submit(text) }.buttonStyle(LoonaActionStyle(primary: true))
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(LoonaStyle.background)
    }
}

struct ConnectionView: View {
    @EnvironmentObject var store: AppStore
    let close: () -> Void
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    @State private var savedServers = UserDefaults.standard.stringArray(forKey: "loonaSavedServers") ?? []
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Server Emby").font(.title.bold())
            if store.connected {
                Text("Sei connesso a " + (store.emby.base?.host ?? "Emby"))
                HStack {
                    Button("Aggiorna libreria") { Task { await store.refresh(); close() } }
                    Button("Disconnetti", role: .destructive) { Task { await store.disconnect(); close() } }
                    Button("Chiudi") { close() }
                }
            } else {
                Text("Accedi con un account autorizzato sul tuo server.").foregroundStyle(.secondary)
                if !savedServers.isEmpty {
                    Text("Server già utilizzati").font(.caption).foregroundStyle(LoonaStyle.muted)
                    ForEach(savedServers, id: \.self) { server in
                        Button { address = server } label: { Label(server, systemImage: "server.rack") }
                            .buttonStyle(LoonaActionStyle())
                    }
                }
                TextField("https://server:porta", text: $address)
                TextField("Nome utente", text: $username)
                SecureField("Password", text: $password)
                HStack {
                    Button("Annulla") { close() }
                    Spacer()
                    Button("Collega") {
                        Task {
                            if await store.connect(address: address, username: username, password: password) {
                                let server = address.trimmingCharacters(in: .whitespacesAndNewlines)
                                let recent = [server] + savedServers.filter { $0 != server }
                                UserDefaults.standard.set(Array(recent.prefix(10)), forKey: "loonaSavedServers")
                                password = ""
                                close()
                            }
                        }
                    }.buttonStyle(.borderedProminent).disabled(address.isEmpty || username.isEmpty || store.busy)
                }
                if let error = store.error {
                    Text(error).foregroundStyle(.red).font(.caption)
                    Button("Chiudi messaggio") { store.error = nil }
                }
            }
        }.padding(24).frame(maxWidth: 520, alignment: .leading)
            .background(LoonaStyle.panel, in: RoundedRectangle(cornerRadius: 18))
    }
}
