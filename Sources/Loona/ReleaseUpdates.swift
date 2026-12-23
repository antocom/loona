import Foundation
import SwiftUI

struct LoonaRelease: Decodable, Equatable {
    let tag_name: String
    let body: String?
    var version: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }
    var page: URL { URL(string: "https://github.com/antocom/loona/releases/tag/")!.appendingPathComponent(tag_name) }
}

enum LoonaVersionInfo {
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.7.5"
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

@MainActor
final class ReleaseUpdates: ObservableObject {
    static let shared = ReleaseUpdates()
    @Published private(set) var available: LoonaRelease?
    @Published private(set) var status = ""
    @Published private(set) var checking = false
    private var lastCheck: Date?
    private var dismissedTag: String?
    private let current = LoonaVersionInfo.current

    var shouldShow: Bool { available != nil && available?.tag_name != dismissedTag }

    func dismiss() {
        dismissedTag = available?.tag_name
        objectWillChange.send()
    }

    func check(manual: Bool = false) async {
        guard !checking else { return }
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
}
