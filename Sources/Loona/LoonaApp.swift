import SwiftUI
import AVKit

@main
struct LoonaApp: App {
    @StateObject private var store = AppStore()
    var body: some Scene {
        WindowGroup {
            LibraryView().environmentObject(store)
                .frame(minWidth: 850, minHeight: 560)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Importa video…") { store.importFiles() }.keyboardShortcut("i", modifiers: [.command])
            }
        }
    }
}

enum LibrarySection: String, CaseIterable, Identifiable {
    case all = "Tutta la libreria"
    case continueWatching = "Continua a guardare"
    case local = "Sul Mac"
    case server = "Server Emby"
    case watched = "Già visti"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .continueWatching: return "play.circle"
        case .local: return "folder"
        case .server: return "server.rack"
        case .watched: return "checkmark.circle"
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var section: LibrarySection? = .all
    @State private var search = ""
    @State private var connecting = false
    @State private var showingPlayer = false
    @State private var pendingPlay: MediaItem?
    private var current: LibrarySection { section ?? .all }
    private var items: [MediaItem] {
        let all = store.local + store.remote
        let filtered: [MediaItem]
        switch current {
        case .all: filtered = all
        case .local: filtered = store.local
        case .server: filtered = store.remote
        case .watched: filtered = all.filter(\.watched)
        case .continueWatching: filtered = all.filter { ($0.position ?? 0) > 0 && !$0.watched }
        }
        return filtered.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Section("Esplora") {
                    ForEach(LibrarySection.allCases) { entry in
                        Label(entry.rawValue, systemImage: entry.icon).tag(entry)
                    }
                }
                Section("Sorgenti") {
                    Label("Mac locale", systemImage: "internaldrive")
                    Button { connecting = true } label: {
                        Label(store.connected ? "Gestisci Emby" : "Collega Emby", systemImage: "server.rack")
                    }.buttonStyle(.plain)
                }
            }
            .navigationTitle("Loona")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(current.rawValue).font(.system(size: 30, weight: .bold))
                        Text("\(items.count) elementi").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { store.importFiles() } label: { Label("Importa", systemImage: "plus") }
                    if current == .server {
                        Button { if store.connected { Task { await store.refresh() } } else { connecting = true } } label: {
                            Label(store.connected ? "Aggiorna" : "Collega", systemImage: store.connected ? "arrow.clockwise" : "link")
                        }
                    }
                }.padding(24)
                Divider()
                if items.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: current.icon).font(.system(size: 44)).foregroundStyle(.secondary)
                        Text(search.isEmpty ? "Nessun video disponibile" : "Nessun risultato").font(.title2.bold())
                        if search.isEmpty {
                            Text(current == .server && !store.connected ? "Collega il tuo server Emby per vedere la libreria." : "Importa video dal Mac o collega un server Emby.")
                                .foregroundStyle(.secondary).multilineTextAlignment(.center)
                            HStack {
                                Button("Importa video") { store.importFiles() }
                                Button("Collega Emby") { connecting = true }
                            }
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).padding()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 18)], alignment: .leading, spacing: 22) {
                            ForEach(items) { item in
                                Button { store.selected = item } label: { MediaCard(item: item) }
                                    .buttonStyle(.plain)
                            }
                        }.padding(24)
                    }
                }
            }
            .searchable(text: $search, prompt: "Cerca un titolo")
        }
        .onChange(of: section) { _ in search = "" }
        .sheet(isPresented: $connecting) { ConnectionView().environmentObject(store) }
        .sheet(item: $store.selected, onDismiss: {
            if let item = pendingPlay {
                pendingPlay = nil
                Task {
                    await store.play(item)
                    if store.player != nil { showingPlayer = true }
                }
            }
        }) { item in
            DetailView(item: item, play: {
                pendingPlay = item
                store.selected = nil
            }).environmentObject(store)
        }
        .sheet(isPresented: $showingPlayer, onDismiss: { store.stop() }) {
            PlayerScreen().environmentObject(store)
        }
        .alert("Loona", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .overlay(alignment: .topTrailing) {
            if store.busy { ProgressView().controlSize(.small).padding() }
        }
    }
}

struct MediaCard: View {
    @EnvironmentObject var store: AppStore
    let item: MediaItem
    @State private var image: NSImage?
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [.indigo.opacity(0.85), .black.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing))
                if let image {
                    GeometryReader { geo in
                        Image(nsImage: image).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height).clipped()
                    }.clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Image(systemName: item.isRemote ? "film" : "play.rectangle")
                        .font(.system(size: 36)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .aspectRatio(0.72, contentMode: .fit)
            .overlay(alignment: .topTrailing) {
                if item.watched {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).padding(8)
                }
            }
            Text(item.title).font(.headline).lineLimit(2).foregroundStyle(.primary)
            if !item.subtitle.isEmpty {
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: item.id) {
            if item.isRemote {
                guard item.imageTag != nil else { return }
                if let data = try? await store.emby.imageData(item) { image = NSImage(data: data) }
            } else if let path = item.filePath {
                let asset = AVURLAsset(url: URL(fileURLWithPath: path))
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 500, height: 700)
                if let frame = try? await generator.image(at: CMTime(seconds: 10, preferredTimescale: 600)) {
                    image = NSImage(cgImage: frame.image, size: .zero)
                }
            }
        }
    }
}

struct DetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let item: MediaItem
    let play: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                Text(item.title).font(.title.bold())
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
            }
            if !item.subtitle.isEmpty { Text(item.subtitle).foregroundStyle(.secondary) }
            if let overview = item.overview, !overview.isEmpty {
                ScrollView { Text(overview).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 180)
            }
            HStack {
                Button { play() } label: { Label((item.position ?? 0) > 0 && !item.watched ? "Riprendi" : "Riproduci", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent)
                Button(item.watched ? "Segna come non visto" : "Segna come visto") {
                    Task { await store.toggleWatched(item) }
                }
                if item.isRemote && item.canDownload {
                    Button("Scarica sul Mac") { Task { await store.download(item) } }.disabled(store.busy)
                }
                if !item.isRemote {
                    Button("Rimuovi dalla libreria", role: .destructive) { store.removeLocal(item); dismiss() }
                }
            }
        }.padding(24).frame(width: 520, alignment: .leading)
    }
}

struct ConnectionView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Server Emby").font(.title.bold())
            if store.connected {
                Text("Sei connesso a " + (store.emby.base?.host ?? "Emby"))
                HStack {
                    Button("Disconnetti", role: .destructive) { Task { await store.disconnect(); dismiss() } }
                    Button("Chiudi") { dismiss() }
                }
            } else {
                Text("Accedi con un account autorizzato sul tuo server.").foregroundStyle(.secondary)
                TextField("https://server:porta", text: $address)
                TextField("Nome utente", text: $username)
                SecureField("Password", text: $password)
                HStack {
                    Button("Annulla") { dismiss() }
                    Spacer()
                    Button("Collega") {
                        Task {
                            if await store.connect(address: address, username: username, password: password) {
                                password = ""
                                dismiss()
                            }
                        }
                    }.buttonStyle(.borderedProminent).disabled(address.isEmpty || username.isEmpty || store.busy)
                }
                if let error = store.error {
                    Text(error).foregroundStyle(.red).font(.caption)
                    Button("Chiudi messaggio") { store.error = nil }
                }
            }
        }.padding(24).frame(width: 420)
    }
}

struct NativePlayer: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) { view.player = player }
}

struct PlayerScreen: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(store.playingItem?.title ?? "Riproduzione").font(.headline)
                Spacer()
                Button("Chiudi") { dismiss() }
            }.padding(12)
            if let player = store.player { NativePlayer(player: player) }
        }.frame(minWidth: 800, minHeight: 480)
    }
}
