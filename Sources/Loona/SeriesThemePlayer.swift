import AVFoundation
import Combine
import Foundation

@MainActor
final class SeriesThemePlayer: ObservableObject {
    private var player: AVAudioPlayer?
    private var generation = UUID()

    func start(seriesID: String, service: EmbyService, volume: Double) async {
        stop()
        let current = UUID()
        generation = current
        guard let data = try? await service.seriesThemeData(seriesID),
              !Task.isCancelled, generation == current,
              let next = try? AVAudioPlayer(data: data) else { return }
        next.volume = Float(min(1, max(0, volume)))
        next.numberOfLoops = -1
        next.prepareToPlay()
        player = next
        next.play()
    }

    func setVolume(_ volume: Double) {
        player?.volume = Float(min(1, max(0, volume)))
    }

    func stop() {
        generation = UUID()
        player?.stop()
        player = nil
    }
}
