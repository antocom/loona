import AppKit
import Foundation
import SwiftUI

struct LoonaAsset: Decodable, Equatable {
    let name: String
    let browser_download_url: String
}

struct LoonaRelease: Decodable, Equatable {
    let tag_name: String
    let body: String?
    let assets: [LoonaAsset]?
    var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    var page: URL { URL(string: "https://github.com/antocom/loona/releases/tag/")!.appendingPathComponent(tag_name) }
    var macZip: URL? {
        assets?.first { $0.name == "Loona-macOS.zip" }
            .flatMap { URL(string: $0.browser_download_url) }
    }
}

enum LoonaVersionInfo {
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.8.0"
    }
}

enum LoonaVersion {
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ value: String) -> [Int]? {
            let pieces = value.split(separator: ".", omittingEmptySubsequences: false)
            guard pieces.count == 3 else { return nil }
            let numbers = pieces.compactMap { Int($0) }
            return numbers.count == 3 && numbers.allSatisfy { $0 >= 0 } ? numbers : nil
        }
        guard let a = parts(candidate), let b = parts(current) else { return false }
        return b.lexicographicallyPrecedes(a)
    }
}

private enum UpdateError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

private final class UpdateDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private let completion: @Sendable (Result<URL, Error>) -> Void
    private var session: URLSession?
    private var finished = false

    init(onProgress: @escaping @Sendable (Double) -> Void,
         completion: @escaping @Sendable (Result<URL, Error>) -> Void) {
        self.onProgress = onProgress
        self.completion = completion
    }

    func start(_ url: URL) {
        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        self.session = session
        session.downloadTask(with: url).resume()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        if totalBytesExpectedToWrite > 0 {
            onProgress(min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let http = downloadTask.response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            finish(.failure(URLError(.badServerResponse)))
            return
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("loona-download-\(UUID().uuidString).zip")
        do {
            try FileManager.default.copyItem(at: location, to: destination)
            finish(.success(destination))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
    }

    private func finish(_ result: Result<URL, Error>) {
        guard !finished else { return }
        finished = true
        session?.finishTasksAndInvalidate()
        completion(result)
    }
}

@MainActor
final class ReleaseUpdates: ObservableObject {
    static let shared = ReleaseUpdates()
    @Published private(set) var available: LoonaRelease?
    @Published private(set) var status = ""
    @Published private(set) var checking = false
    @Published private(set) var updating = false
    @Published private(set) var progress: Double?
    @Published private(set) var updateMessage = ""
    @Published private(set) var updateError: String?
    private var lastCheck: Date?
    private var dismissedTag: String?
    private var downloader: UpdateDownload?
    private let current = LoonaVersionInfo.current

    var shouldShow: Bool { available != nil && available?.tag_name != dismissedTag }

    func dismiss() {
        dismissedTag = available?.tag_name
        objectWillChange.send()
    }

    func clearUpdateError() { updateError = nil }

    func check(manual: Bool = false) async {
        guard !checking, !updating else { return }
        if !manual, let lastCheck, Date().timeIntervalSince(lastCheck) < 6 * 3600 { return }
        checking = true
        defer { checking = false }
        do {
            var request = URLRequest(url: URL(string: "https://api.github.com/repos/antocom/loona/releases/latest")!)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let release = try JSONDecoder().decode(LoonaRelease.self, from: data)
            lastCheck = Date()
            available = LoonaVersion.isNewer(release.version, than: current) ? release : nil
            if manual {
                dismissedTag = nil
                status = available == nil ? "Loona è aggiornato." : "Aggiornamento disponibile."
            }
        } catch {
            if manual { status = "Impossibile verificare gli aggiornamenti. Riprova più tardi." }
        }
    }

    func installAvailableUpdate() async {
        guard !updating else { return }
        guard let release = available else { return }
        guard let url = release.macZip else {
            updateError = "Il pacchetto macOS non è presente in questa release."
            return
        }
        updating = true
        updateError = nil
        progress = 0
        updateMessage = "Scarico Loona \(release.version)…"
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("loona-update-\(UUID().uuidString)")
        do {
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            let zip = try await download(url) { [weak self] value in
                self?.progress = value
            }
            let archive = work.appendingPathComponent("Loona.zip")
            try fm.moveItem(at: zip, to: archive)
            progress = 1
            updateMessage = "Installo Loona \(release.version)…"
            let extracted = work.appendingPathComponent("extracted")
            try runTool("/usr/bin/ditto", ["-x", "-k", archive.path, extracted.path])
            let newApp = try findApp(in: extracted)
            let currentApp = Bundle.main.bundleURL
            guard currentApp.pathExtension == "app" else {
                throw UpdateError.message("Loona non è dentro un'applicazione macOS.")
            }
            guard fm.isWritableFile(atPath: currentApp.deletingLastPathComponent().path) else {
                throw UpdateError.message("Sposta Loona nella cartella Applicazioni per aggiornarlo.")
            }
            try scheduleSwap(current: currentApp, replacement: newApp, work: work)
            updateMessage = "Riavvio Loona…"
            try? await Task.sleep(nanoseconds: 700_000_000)
            NSApplication.shared.terminate(nil)
        } catch {
            try? fm.removeItem(at: work)
            updateError = "Aggiornamento non riuscito: \(error.localizedDescription)"
            updating = false
            progress = nil
            updateMessage = ""
        }
    }

    private func download(_ url: URL, onProgress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let task = UpdateDownload(
                onProgress: { value in
                    Task { @MainActor in onProgress(value) }
                },
                completion: { result in
                    continuation.resume(with: result)
                }
            )
            downloader = task
            task.start(url)
        }
    }

    private func runTool(_ path: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError.message("Il pacchetto scaricato non si è aperto.")
        }
    }

    private func findApp(in directory: URL) throws -> URL {
        guard let enumerator = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ) else { throw UpdateError.message("Pacchetto non valido.") }
        for case let url as URL in enumerator where url.pathExtension == "app" {
            return url
        }
        throw UpdateError.message("L'applicazione non è presente nel pacchetto.")
    }

    private func scheduleSwap(current: URL, replacement: URL, work: URL) throws {
        let script = """
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        /bin/rm -rf "$2"
        /usr/bin/ditto "$3" "$2"
        /usr/bin/xattr -dr com.apple.quarantine "$2" 2>/dev/null
        /usr/bin/open "$2"
        /bin/rm -rf "$4"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", "(\(script)) >/dev/null 2>&1 &", "loona-update",
            String(ProcessInfo.processInfo.processIdentifier),
            current.path, replacement.path, work.path
        ]
        try process.run()
        process.waitUntilExit()
    }
}
