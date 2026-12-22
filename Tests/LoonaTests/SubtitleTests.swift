import XCTest
@testable import Loona

final class SubtitleTests: XCTestCase {
    func testAudioTrackMappingUsesLanguagesWhenOrderDiffers() {
        let mapping = AudioTrackMatching.mapping(server: [(1, "ita"), (3, "eng")], options: ["en", "it"])
        XCTAssertEqual(mapping?[1], 1)
        XCTAssertEqual(mapping?[3], 0)
        XCTAssertNil(AudioTrackMatching.mapping(server: [(1, "ita")], options: ["en"]))
    }

    func testSubtitleDelay() {
        XCTAssertEqual(SubtitleTiming.sourceTime(videoTime: 5, delay: 250), 4.75)
        XCTAssertEqual(SubtitleTiming.sourceTime(videoTime: 5, delay: -250), 5.25)
        XCTAssertEqual(SubtitleTiming.clamp(20_000), 10_000)
        XCTAssertEqual(SubtitleTiming.clamp(-20_000), -10_000)
    }

    func testDelayedCueSelection() {
        let cues = [SubtitleCue(start: 1, end: 2, text: "Uno"),
                    SubtitleCue(start: 3, end: 4, text: "Due")]
        let time = SubtitleTiming.sourceTime(videoTime: 2.1, delay: 250)
        XCTAssertEqual(SubtitleTiming.cue(at: time, in: cues)?.text, "Uno")
        XCTAssertNil(SubtitleTiming.cue(at: 2.5, in: cues))
        XCTAssertEqual(SubtitleTiming.cue(at: 3, in: cues)?.text, "Due")
    }

    func testWebVTTTimingAndText() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:03.500
        <i>Ciao</i> &amp; benvenuto

        00:04.000 --> 00:05.000 align:center
        Arrivederci
        """
        let cues = WebVTT.cues(from: Data(vtt.utf8))
        XCTAssertEqual(cues.count, 2)
        XCTAssertEqual(cues.first, SubtitleCue(start: 1, end: 3.5, text: "Ciao & benvenuto"))
        XCTAssertEqual(cues.last?.start, 4)
    }

    func testEmbyTrackLanguageDecoding() throws {
        let track = try JSONDecoder().decode(EmbyMediaTrack.self,
            from: Data(#"{"Index":2,"Type":"Audio","Language":"ita","DisplayTitle":"Italiano · AC3"}"#.utf8))
        XCTAssertEqual(track.type, "Audio")
        XCTAssertEqual(track.Index, 2)
        XCTAssertEqual(track.name, "Italiano · AC3")
    }
}
