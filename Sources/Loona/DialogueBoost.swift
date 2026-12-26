import AVFoundation
import MediaToolbox

/// Voice clarity presets. Dialog Boost lifts quiet dialogue and lowers loud peaks.
enum DialogueBoost: String, CaseIterable, Identifiable {
    case off, medium, strong

    var id: String { rawValue }

    var name: String {
        switch self {
        case .off: return "Spento"
        case .medium: return "Medio"
        case .strong: return "Forte"
        }
    }

    var detail: String {
        switch self {
        case .off: return "Suono originale."
        case .medium: return "Voce più chiara, suoni forti più bassi."
        case .strong: return "Voce molto più chiara per ambienti rumorosi."
        }
    }

    /// Level in dBFS where the compressor starts to lower peaks.
    var thresholdDB: Float {
        switch self {
        case .off: return 0
        case .medium: return -24
        case .strong: return -30
        }
    }

    var ratio: Float {
        switch self {
        case .off: return 1
        case .medium: return 4
        case .strong: return 6
        }
    }

    /// Fixed gain in dB added after compression to lift quiet speech.
    var makeupDB: Float {
        switch self {
        case .off: return 0
        case .medium: return 8
        case .strong: return 12
        }
    }

    static func lookup(_ id: String?) -> DialogueBoost {
        allCases.first { $0.rawValue == id } ?? .off
    }

    static func load() -> DialogueBoost {
        lookup(UserDefaults.standard.string(forKey: "dialogueBoost"))
    }
}

/// Compressor used by Dialog Boost. The envelope follows the signal level and
/// the gain curve lowers everything above the threshold by the chosen ratio,
/// then adds the makeup gain so quiet speech gets louder.
struct DialogueBoostProcessor {
    let level: DialogueBoost
    private var envelope: Float = 0
    private var smoothGain: Float = 1
    private let attack: Float
    private let release: Float

    init(level: DialogueBoost, sampleRate: Double = 48_000) {
        self.level = level
        let rate = Float(max(1, sampleRate))
        attack = expf(-1 / (rate * 0.005))
        release = expf(-1 / (rate * 0.15))
    }

    mutating func reset() {
        envelope = 0
        smoothGain = 1
    }

    static func gainDB(envelopeDB: Float, level: DialogueBoost) -> Float {
        guard level != .off else { return 0 }
        let over = max(0, envelopeDB - level.thresholdDB)
        return level.makeupDB - over * (1 - 1 / level.ratio)
    }

    /// Processes [count] samples spaced by [stride] (1 for mono, channels for interleaved).
    mutating func process(_ samples: UnsafeMutablePointer<Float>, count: Int, stride: Int = 1) {
        guard level != .off, count > 0, stride > 0 else { return }
        for i in 0..<count {
            let index = i * stride
            let input = samples[index]
            let magnitude = abs(input)
            envelope = magnitude > envelope
                ? attack * envelope + (1 - attack) * magnitude
                : release * envelope + (1 - release) * magnitude
            let levelDB = 20 * log10f(max(envelope, 1e-5))
            let target = powf(10, Self.gainDB(envelopeDB: levelDB, level: level) / 20)
            smoothGain = target > smoothGain
                ? attack * smoothGain + (1 - attack) * target
                : release * smoothGain + (1 - release) * target
            samples[index] = min(0.98, max(-0.98, input * smoothGain))
        }
    }

    /// Array helper for tests and simple buffers.
    mutating func process(samples: [Float]) -> [Float] {
        guard level != .off, !samples.isEmpty else { return samples }
        var output = samples
        output.withUnsafeMutableBufferPointer { buffer in
            if let base = buffer.baseAddress { process(base, count: buffer.count) }
        }
        return output
    }
}

/// State shared with the audio tap callbacks.
private final class DialogueBoostTapStorage {
    private var processors: [DialogueBoostProcessor] = []
    private let level: DialogueBoost
    private var floatFormat = false

    init(level: DialogueBoost) { self.level = level }

    func prepare(format: AudioStreamBasicDescription) {
        let rate = format.mSampleRate > 0 ? format.mSampleRate : 48_000
        floatFormat = format.mFormatID == kAudioFormatLinearPCM
            && (format.mFormatFlags & kAudioFormatFlagIsFloat) != 0
            && format.mBitsPerChannel == 32
        processors = (0..<8).map { _ in DialogueBoostProcessor(level: level, sampleRate: rate) }
    }

    func reset() {
        for index in processors.indices { processors[index].reset() }
    }

    func process(_ list: UnsafeMutablePointer<AudioBufferList>) {
        guard floatFormat, !processors.isEmpty else { return }
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        for (index, buffer) in buffers.enumerated() {
            guard let data = buffer.mData else { continue }
            let channels = max(1, Int(buffer.mNumberChannels))
            let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
            guard frames > 0 else { continue }
            let samples = data.bindMemory(to: Float.self, capacity: frames * channels)
            let slot = min(index, processors.count - 1)
            processors[slot].process(samples, count: frames, stride: channels)
        }
    }
}

private let dialogueBoostTapInit: MTAudioProcessingTapInitCallback = { _, clientInfo, storageOut in
    storageOut.pointee = clientInfo
}

private let dialogueBoostTapFinalize: MTAudioProcessingTapFinalizeCallback = { tap in
    Unmanaged<DialogueBoostTapStorage>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
}

private let dialogueBoostTapPrepare: MTAudioProcessingTapPrepareCallback = { tap, _, format in
    Unmanaged<DialogueBoostTapStorage>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
        .takeUnretainedValue().prepare(format: format.pointee)
}

private let dialogueBoostTapUnprepare: MTAudioProcessingTapUnprepareCallback = { tap in
    Unmanaged<DialogueBoostTapStorage>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
        .takeUnretainedValue().reset()
}

private let dialogueBoostTapProcess: MTAudioProcessingTapProcessCallback = { tap, frames, _, list, framesOut, flagsOut in
    guard MTAudioProcessingTapGetSourceAudio(tap, frames, list, flagsOut, nil, framesOut) == noErr else { return }
    Unmanaged<DialogueBoostTapStorage>.fromOpaque(MTAudioProcessingTapGetStorage(tap))
        .takeUnretainedValue().process(list)
}

enum DialogueBoostAudio {
    /// Builds an audio mix that applies Dialog Boost to every audio track of
    /// the asset. Returns nil when no audio track can be tapped, for example
    /// for segmented HLS streams.
    static func audioMix(for asset: AVAsset, level: DialogueBoost) async -> AVMutableAudioMix? {
        guard level != .off else { return nil }
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio), !tracks.isEmpty else {
            return nil
        }
        var parameters: [AVMutableAudioMixInputParameters] = []
        for track in tracks {
            let storage = Unmanaged.passRetained(DialogueBoostTapStorage(level: level)).toOpaque()
            var callbacks = MTAudioProcessingTapCallbacks(
                version: kMTAudioProcessingTapCallbacksVersion_0,
                clientInfo: storage,
                init: dialogueBoostTapInit,
                finalize: dialogueBoostTapFinalize,
                prepare: dialogueBoostTapPrepare,
                unprepare: dialogueBoostTapUnprepare,
                process: dialogueBoostTapProcess)
            #if compiler(>=6.2)
            var tap: MTAudioProcessingTap?
            let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks,
                                                    kMTAudioProcessingTapCreationFlag_PostEffects, &tap)
            #else
            var unmanagedTap: Unmanaged<MTAudioProcessingTap>?
            let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks,
                                                    kMTAudioProcessingTapCreationFlag_PostEffects, &unmanagedTap)
            let tap = unmanagedTap?.takeRetainedValue()
            #endif
            guard status == noErr, let tap else {
                Unmanaged<DialogueBoostTapStorage>.fromOpaque(storage).release()
                continue
            }
            let input = AVMutableAudioMixInputParameters(track: track)
            input.audioTapProcessor = tap
            parameters.append(input)
        }
        guard !parameters.isEmpty else { return nil }
        let mix = AVMutableAudioMix()
        mix.inputParameters = parameters
        return mix
    }
}
