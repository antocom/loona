import AVFoundation

/// Automatic subtitle alignment. Loona measures where speech starts in the
/// audio and finds the offset that lines the subtitle cues up with it.
enum SubtitleSync {
    /// Seconds per loudness frame.
    static let frameDuration = 0.05
    /// How far the alignment may move the subtitles, in seconds.
    static let limit = 10.0
    /// Sample rate used for the analysis.
    static let sampleRate = 8_000.0

    /// Loudness in dB for every [frameDuration] slice of mono samples.
    static func frameLevels(samples: [Float], sampleRate: Double,
                            frameDuration: Double = frameDuration) -> [Float] {
        let size = max(1, Int((max(1, sampleRate) * frameDuration).rounded()))
        var levels: [Float] = []
        levels.reserveCapacity(samples.count / size + 1)
        var index = 0
        while index < samples.count {
            let end = min(samples.count, index + size)
            var sum: Float = 0
            for i in index..<end { sum += samples[i] * samples[i] }
            levels.append(10 * log10f(max(sum / Float(max(1, end - index)), 1e-10)))
            index = end
        }
        return levels
    }

    /// Marks frames that probably contain speech, using the quietest and the
    /// loudest parts of the analysed audio as reference.
    static func speechFrames(levels: [Float]) -> [Bool] {
        guard levels.count >= 10 else { return levels.map { _ in false } }
        let sorted = levels.sorted()
        func percentile(_ fraction: Double) -> Float {
            sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * fraction)))]
        }
        let floor = percentile(0.2)
        let peak = percentile(0.95)
        guard peak - floor >= 8 else { return levels.map { _ in false } }
        let threshold = floor + (peak - floor) * 0.35
        return levels.map { $0 >= threshold }
    }

    /// Offset in seconds to ADD to every subtitle cue. A positive value delays
    /// the subtitles. Each cue start is compared with the nearest speech onset
    /// and the offset with the highest total match wins. Returns nil when the
    /// cue starts do not give a clear match.
    static func offset(cueStarts: [Double], speech: [Bool],
                       frameDuration: Double = frameDuration,
                       limit: Double = limit) -> (offset: Double, score: Double)? {
        guard cueStarts.count >= 4, !speech.isEmpty, frameDuration > 0, limit > 0 else { return nil }
        var onsets: [Double] = []
        for (index, active) in speech.enumerated() where active && (index == 0 || !speech[index - 1]) {
            onsets.append(Double(index) * frameDuration)
        }
        guard !onsets.isEmpty else { return nil }
        let audioLength = Double(speech.count) * frameDuration
        let maxFrames = max(1, Int((limit / frameDuration).rounded()))
        let starts = cueStarts.filter { $0 >= 0 && $0 <= audioLength + Double(maxFrames) * frameDuration }
        guard starts.count >= 4 else { return nil }
        // A cue may start a little before or after the speech onset; the match
        // weakens with distance so the closest average shift wins.
        let window = 0.6
        func match(start: Double, offset: Double) -> Double {
            let target = start + offset
            var low = 0, high = onsets.count
            while low < high {
                let mid = (low + high) / 2
                if onsets[mid] < target { low = mid + 1 } else { high = mid }
            }
            var distance = Double.greatestFiniteMagnitude
            if low < onsets.count { distance = abs(onsets[low] - target) }
            if low > 0 { distance = min(distance, abs(onsets[low - 1] - target)) }
            return max(0, 1 - distance / window)
        }
        // Test the smallest moves first so an already aligned subtitle stays put.
        var frames: [Int] = []
        for step in 0...maxFrames {
            if step > 0 { frames.append(-step) }
            frames.append(step)
        }
        var results: [(offset: Double, score: Double)] = []
        for frameOffset in frames {
            let offset = Double(frameOffset) * frameDuration
            var total = 0.0
            for start in starts { total += match(start: start, offset: offset) }
            results.append((offset, total / Double(starts.count)))
        }
        guard let best = results.map(\.score).max(), best >= 0.35 else { return nil }
        let tolerance = max(0.005, best * 0.01)
        let choice = results.first { $0.score >= best - tolerance } ?? results[0]
        return (choice.offset, choice.score)
    }

    /// Reads the first [maxSeconds] of audio and returns the speech frames.
    static func speechFrames(for asset: AVAsset, maxSeconds: Double = 240) async throws -> [Bool] {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw ClientError.message("Il video non ha una traccia audio da analizzare.")
        }
        return try await Task.detached(priority: .utility) {
            let reader = try AVAssetReader(asset: asset)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else {
                throw ClientError.message("Analisi audio non disponibile per questo file.")
            }
            reader.add(output)
            guard reader.startReading() else {
                throw reader.error ?? ClientError.message("Lettura dell'audio non riuscita.")
            }
            let limit = Int(maxSeconds * sampleRate)
            var samples: [Float] = []
            samples.reserveCapacity(min(limit, Int(120 * sampleRate)))
            while samples.count < limit, let buffer = output.copyNextSampleBuffer() {
                defer { CMSampleBufferInvalidate(buffer) }
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
                var length = 0
                var pointer: UnsafeMutablePointer<Int8>?
                guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil,
                                                  totalLengthOut: &length, dataPointerOut: &pointer) == noErr,
                      let pointer else { continue }
                let count = length / MemoryLayout<Int16>.size
                let values = UnsafeRawPointer(pointer).bindMemory(to: Int16.self, capacity: count)
                let remaining = min(count, limit - samples.count)
                for i in 0..<remaining { samples.append(Float(values[i]) / 32768) }
            }
            reader.cancelReading()
            let levels = frameLevels(samples: samples, sampleRate: sampleRate)
            return speechFrames(levels: levels)
        }.value
    }
}
