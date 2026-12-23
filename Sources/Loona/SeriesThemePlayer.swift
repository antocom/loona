import AVFoundation
import Combine
import Foundation

@MainActor
final class SeriesThemePlayer: ObservableObject {
    private var player: AVAudioPlayer?
    private var tempURL: URL?
    private var generation = UUID()
    private var volume: Double = 0.6

    func start(seriesID: String, service: EmbyService, volume: Double) async {
        stop()
        self.volume = volume
        let current = UUID()
        generation = current
        guard let data = try? await service.seriesThemeData(seriesID),
              !data.isEmpty,
              !Task.isCancelled, generation == current else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("loona-theme-\(current.uuidString).\(Self.fileExtension(for: data))")
        do {
            try data.write(to: url)
            let next = try AVAudioPlayer(contentsOf: url)
            next.numberOfLoops = -1
            next.volume = Float(min(1, max(0, volume)))
            next.prepareToPlay()
            guard next.play() else { throw CocoaError(.fileReadCorruptFile) }
            player = next
            tempURL = url
        } catch {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func setVolume(_ volume: Double) {
        self.volume = volume
        player?.volume = Float(min(1, max(0, volume)))
    }

    func stop() {
        generation = UUID()
        player?.stop()
        player = nil
        if let tempURL { try? FileManager.default.removeItem(at: tempURL) }
        tempURL = nil
    }

    private static func fileExtension(for data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        func matches(_ offset: Int, _ text: String) -> Bool {
            let expected = Array(text.utf8)
            guard bytes.count >= offset + expected.count else { return false }
            return Array(bytes[offset..<(offset + expected.count)]) == expected
        }
        if matches(0, "fLaC") { return "flac" }
        if matches(0, "OggS") { return "ogg" }
        if matches(0, "RIFF") { return "wav" }
        if matches(4, "ftyp") { return "m4a" }
        return "mp3"
    }
}
