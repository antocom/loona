import AVFoundation
import Combine
import Foundation

@MainActor
final class SeriesThemePlayer: ObservableObject {
    private var engine: AVAudioEngine?
    private var node: AVAudioPlayerNode?
    private var equalizer: AVAudioUnitEQ?
    private var file: AVAudioFile?
    private var tempURL: URL?
    private var generation = UUID()
    private var volume: Double = 0.6

    func start(seriesID: String, service: EmbyService, volume: Double) async {
        stop()
        self.volume = volume
        let current = UUID()
        generation = current
        guard let data = try? await service.seriesThemeData(seriesID),
              !Task.isCancelled, generation == current else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("loona-theme-\(current.uuidString).audio")
        do {
            try data.write(to: url)
            let next = try AVAudioFile(forReading: url)
            let nextEngine = AVAudioEngine()
            let nextNode = AVAudioPlayerNode()
            let nextEQ = AVAudioUnitEQ(numberOfBands: 0)
            nextEngine.attach(nextNode)
            nextEngine.attach(nextEQ)
            nextEngine.connect(nextNode, to: nextEQ, format: next.processingFormat)
            nextEngine.connect(nextEQ, to: nextEngine.mainMixerNode, format: next.processingFormat)
            let frames = AVAudioFrameCount(next.length)
            guard frames > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: next.processingFormat, frameCapacity: frames)
            else { throw CocoaError(.fileReadCorruptFile) }
            try next.read(into: buffer)
            applyGain(nextEQ, volume: volume)
            nextEngine.prepare()
            try nextEngine.start()
            await nextNode.scheduleBuffer(buffer, at: nil, options: .loops)
            nextNode.play()
            engine = nextEngine
            node = nextNode
            equalizer = nextEQ
            file = next
            tempURL = url
        } catch {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func setVolume(_ volume: Double) {
        self.volume = volume
        if let equalizer { applyGain(equalizer, volume: volume) }
    }

    func stop() {
        generation = UUID()
        node?.stop()
        engine?.stop()
        node = nil
        engine = nil
        equalizer = nil
        file = nil
        if let tempURL { try? FileManager.default.removeItem(at: tempURL) }
        tempURL = nil
    }

    private func applyGain(_ equalizer: AVAudioUnitEQ, volume: Double) {
        let clamped = min(2, max(0, volume))
        let decibels = clamped <= 0.001 ? -96 : 20 * log10(clamped)
        equalizer.globalGain = Float(min(24, max(-96, decibels)))
    }
}
