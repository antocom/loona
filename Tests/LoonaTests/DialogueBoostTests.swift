import XCTest
@testable import Loona

final class DialogueBoostTests: XCTestCase {
    private func sine(amplitude: Float, seconds: Double = 1.0, rate: Double = 48_000) -> [Float] {
        let count = Int(seconds * rate)
        return (0..<count).map { index in
            amplitude * sinf(2 * .pi * 1_000 * Float(index) / Float(rate))
        }
    }

    func testGainCurveLiftsQuietSpeechAndLowersPeaks() {
        // Medium: quiet speech below the threshold gets only the makeup gain.
        XCTAssertEqual(DialogueBoostProcessor.gainDB(envelopeDB: -40, level: .medium), 8, accuracy: 0.01)
        // Loud peaks are lowered by the ratio.
        XCTAssertEqual(DialogueBoostProcessor.gainDB(envelopeDB: -10, level: .medium),
                       8 - 14 * 0.75, accuracy: 0.01)
        XCTAssertEqual(DialogueBoostProcessor.gainDB(envelopeDB: -10, level: .off), 0)
        XCTAssertEqual(DialogueBoost.lookup("strong"), .strong)
        XCTAssertEqual(DialogueBoost.lookup("unknown"), .off)
        XCTAssertEqual(DialogueBoost.allCases.map(\.name), ["Spento", "Medio", "Forte"])
    }

    func testQuietSpeechGetsLouder() {
        let input = sine(amplitude: 0.02)
        var processor = DialogueBoostProcessor(level: .medium)
        let output = processor.process(samples: input)
        let tail = input.count - 9_600
        let ratio = rms(output[tail...]) / rms(input[tail...])
        XCTAssertGreaterThan(ratio, 2.0)
        XCTAssertLessThan(ratio, 3.0)
    }

    func testLoudPeaksAreReducedAndLimited() {
        let input = sine(amplitude: 0.8)
        var processor = DialogueBoostProcessor(level: .strong)
        let output = processor.process(samples: input)
        let tail = input.count - 9_600
        XCTAssertLessThan(rms(output[tail...]), rms(input[tail...]) * 0.7)
        XCTAssertLessThanOrEqual(output.map { abs($0) }.max() ?? 0, 0.98)
    }

    func testOffLeavesAudioUnchanged() {
        let input = sine(amplitude: 0.5)
        var processor = DialogueBoostProcessor(level: .off)
        XCTAssertEqual(processor.process(samples: input), input)
    }

    private func rms(_ values: ArraySlice<Float>) -> Float {
        let sum = values.reduce(Float(0)) { $0 + $1 * $1 }
        return sqrtf(sum / Float(max(1, values.count)))
    }
}
