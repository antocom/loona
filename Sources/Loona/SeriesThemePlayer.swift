import AVFoundation
import Combine
import Foundation

@MainActor
final class SeriesThemePlayer: ObservableObject {
    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?
    private var generation = UUID()

    func start(seriesID: String, service: EmbyService, volume: Double) async {
        stop()
        let current = UUID()
        generation = current
        guard let asset = try? await service.seriesThemeAsset(seriesID),
              !Task.isCancelled, generation == current else { return }

        let item = AVPlayerItem(asset: asset)
        let next = AVPlayer(playerItem: item)
        next.volume = Float(min(1, max(0, volume)))
        player = next
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self, weak next] _ in
            Task { @MainActor in
                guard let self, let next, self.player === next else { return }
                await next.seek(to: .zero)
                if self.player === next { next.play() }
            }
        }
        next.play()
    }

    func setVolume(_ volume: Double) {
        player?.volume = Float(min(1, max(0, volume)))
    }

    func stop() {
        generation = UUID()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player?.pause()
        player = nil
    }
}
