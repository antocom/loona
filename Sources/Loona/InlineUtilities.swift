import SwiftUI
import WebKit

struct InlineLink: View {
    let title: String
    let destination: URL

    init(_ title: String, destination: URL) {
        self.title = title
        self.destination = destination
    }

    var body: some View {
        Button {
            NotificationCenter.default.post(name: .openLoonaWeb, object: destination)
        } label: {
            Label(title.replacingOccurrences(of: " ↗", with: ""), systemImage: "globe")
        }.buttonStyle(.plain).foregroundStyle(LoonaStyle.accent)
    }
}

struct InlineWebPage: NSViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            view.load(URLRequest(url: url))
        }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let scheme = action.request.url?.scheme?.lowercased()
            decisionHandler(scheme == "https" || scheme == "http" || scheme == "about" ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let scheme = navigationAction.request.url?.scheme?.lowercased(), ["https", "http"].contains(scheme) {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}

struct InlineFileBrowser: View {
    let foldersOnly: Bool
    let complete: ([URL]) -> Void
    @State private var directory = FileManager.default.homeDirectoryForCurrentUser
    @State private var pathText = FileManager.default.homeDirectoryForCurrentUser.path
    @State private var entries: [Entry] = []
    @State private var selection = Set<URL>()
    @State private var error: String?

    private struct Entry: Identifiable {
        let url: URL
        let isDirectory: Bool
        var id: URL { url }
    }

    private let videoExtensions: Set<String> = ["mp4", "m4v", "mov", "mkv", "avi", "webm", "ts", "m2ts"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(foldersOnly ? "Apri la cartella dei dataset IMDb." : "Seleziona video o cartelle da aggiungere alla libreria.")
                .foregroundStyle(LoonaStyle.muted)
            HStack {
                Button { navigate(directory.deletingLastPathComponent()) } label: { Image(systemName: "arrow.up") }
                    .disabled(directory.path == "/").help("Cartella superiore")
                Button { navigate(FileManager.default.homeDirectoryForCurrentUser) } label: { Image(systemName: "house") }.help("Home")
                Button { navigate(URL(fileURLWithPath: "/Volumes", isDirectory: true)) } label: { Image(systemName: "externaldrive") }.help("Volumi")
                TextField("Percorso", text: $pathText).onSubmit {
                    navigate(URL(fileURLWithPath: (pathText as NSString).expandingTildeInPath, isDirectory: true))
                }
            }.buttonStyle(LoonaActionStyle())
            if let error {
                Text(error).foregroundStyle(.orange).textSelection(.enabled)
            }
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(entries) { entry in
                    HStack(spacing: 10) {
                        if !foldersOnly {
                            Toggle("Seleziona", isOn: Binding(
                                get: { selection.contains(entry.url) },
                                set: { selected in
                                    if selected { selection.insert(entry.url) } else { selection.remove(entry.url) }
                                }
                            )).labelsHidden()
                        }
                        Button {
                            if entry.isDirectory { navigate(entry.url) }
                            else if selection.contains(entry.url) { selection.remove(entry.url) }
                            else { selection.insert(entry.url) }
                        } label: {
                            HStack {
                                Image(systemName: entry.isDirectory ? "folder.fill" : "film")
                                    .foregroundStyle(LoonaStyle.accent)
                                Text(entry.url.lastPathComponent).foregroundStyle(LoonaStyle.text)
                                Spacer()
                                if entry.isDirectory { Image(systemName: "chevron.right").foregroundStyle(LoonaStyle.muted) }
                            }.contentShape(Rectangle()).padding(8)
                        }.buttonStyle(.plain)
                    }
                }
            }
            HStack {
                if !foldersOnly {
                    Text("\(selection.count) selezionati").foregroundStyle(LoonaStyle.muted)
                    Button("Aggiungi cartella corrente") { selection.insert(directory) }
                }
                Spacer()
                Button(foldersOnly ? "Seleziona questa cartella" : "Importa selezionati") {
                    complete(foldersOnly ? [directory] : Array(selection))
                }
                .buttonStyle(LoonaActionStyle(primary: true))
                .disabled(!foldersOnly && selection.isEmpty)
            }
        }
        .frame(maxWidth: 850, alignment: .leading)
        .onAppear { reload() }
    }

    private func navigate(_ url: URL) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            error = "Cartella non disponibile."
            return
        }
        directory = url.standardizedFileURL
        pathText = directory.path
        reload()
    }

    private func reload() {
        do {
            let urls = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey], options: [.skipsHiddenFiles])
            entries = urls.compactMap { url -> Entry? in
                let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                guard isDirectory || (!foldersOnly && videoExtensions.contains(url.pathExtension.lowercased())) else { return nil }
                return Entry(url: url.standardizedFileURL, isDirectory: isDirectory)
            }.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending
            }
            error = nil
        } catch {
            entries = []
            self.error = "Impossibile leggere la cartella: " + error.localizedDescription
        }
    }
}
