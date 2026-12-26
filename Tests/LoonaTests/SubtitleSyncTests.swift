import XCTest
@testable import Loona

final class SubtitleSyncTests: XCTestCase {
    private let rate = SubtitleSync.sampleRate

    /// 24 seconds of mono audio: speech bursts on a quiet background.
    private func speechAudio(bursts: [(Double, Double)]) -> [Float] {
        let count = Int(24 * rate)
        var samples = [Float](repeating: 0.0005, count: count)
        for (start, end) in bursts {
            let first = Int(start * rate), last = min(count, Int(end * rate))
            for i in first..<last {
                samples[i] = 0.35 * sinf(2 * .pi * 300 * Float(i) / Float(rate))
            }
        }
        return samples
    }

    func testSpeechFramesFindVoiceOverBackground() {
        let bursts = [(1.0, 2.0), (4.0, 5.0), (8.0, 9.0), (12.0, 13.0), (16.0, 17.0), (20.0, 21.0)]
        let levels = SubtitleSync.frameLevels(samples: speechAudio(bursts: bursts), sampleRate: rate)
        let speech = SubtitleSync.speechFrames(levels: levels)
        XCTAssertEqual(Double(speech.count), 24 / SubtitleSync.frameDuration, accuracy: 1)
        func frame(_ seconds: Double) -> Bool { speech[Int(seconds / SubtitleSync.frameDuration)] }
        XCTAssertTrue(frame(1.5))
        XCTAssertFalse(frame(3.0))
        XCTAssertTrue(frame(12.5))
        XCTAssertFalse(frame(23.0))
    }

    func testOffsetMovesLateSubtitlesBack() {
        let bursts = [(1.0, 2.0), (4.0, 5.0), (8.0, 9.0), (12.0, 13.0), (16.0, 17.0), (20.0, 21.0)]
        let speech = SubtitleSync.speechFrames(
            levels: SubtitleSync.frameLevels(samples: speechAudio(bursts: bursts), sampleRate: rate))
        // Subtitles are 0.8 s late: every cue starts after the speech.
        let late = bursts.map { $0.0 + 0.8 }
        let result = SubtitleSync.offset(cueStarts: late, speech: speech)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.offset ?? 0, -0.8, accuracy: 0.06)
        XCTAssertGreaterThan(result?.score ?? 0, 0.8)
    }

    func testAlignedSubtitlesStayPut() {
        let bursts = [(1.0, 2.0), (4.0, 5.0), (8.0, 9.0), (12.0, 13.0), (16.0, 17.0), (20.0, 21.0)]
        let speech = SubtitleSync.speechFrames(
            levels: SubtitleSync.frameLevels(samples: speechAudio(bursts: bursts), sampleRate: rate))
        let result = SubtitleSync.offset(cueStarts: bursts.map { $0.0 }, speech: speech)
        XCTAssertNotNil(result)
        XCTAssertEqual(result?.offset ?? 1, 0, accuracy: 0.05)
    }

    func testTooFewCuesGiveNoAnswer() {
        let speech = [Bool](repeating: true, count: 200)
        XCTAssertNil(SubtitleSync.offset(cueStarts: [1, 2], speech: speech))
        XCTAssertNil(SubtitleSync.offset(cueStarts: [1, 2, 3, 4], speech: []))
        let silent = SubtitleSync.speechFrames(levels: [Float](repeating: -60, count: 40))
        XCTAssertFalse(silent.contains(true))
        XCTAssertNil(SubtitleSync.offset(cueStarts: [1, 2, 3, 4],
                                         speech: [Bool](repeating: false, count: 200)))
    }
}
