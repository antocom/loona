import XCTest
@testable import Loona

final class SmartPlaybackTests: XCTestCase {
    func testChaptersUseRuntimeAndSmartSkip() {
        let chapters = SmartPlayback.parseChapters([
            ["StartPositionTicks": 0, "Name": "Riepilogo"],
            ["StartPositionTicks": 300_000_000, "Name": "Episodio"],
            ["StartPositionTicks": 1_200_000_000, "Name": "Sigla"],
            ["StartPositionTicks": 1_500_000_000, "Name": "Storia"],
            ["StartPositionTicks": 2_700_000_000, "Name": "Titoli di coda"]
        ], duration: 330)
        XCTAssertEqual(chapters.map(\.start), [0, 30, 120, 150, 270])
        XCTAssertEqual(chapters.last?.end, 330)
        let recap = SmartPlayback.chapterAction(at: 5, chapters: chapters)
        XCTAssertEqual(recap?.target, 30)
        XCTAssertEqual(recap?.label, "Salta riepilogo")
        let intro = SmartPlayback.chapterAction(at: 121, chapters: chapters)
        XCTAssertEqual(intro?.target, 150)
        XCTAssertEqual(intro?.label, "Salta sigla")
        XCTAssertNil(SmartPlayback.chapterAction(at: 60, chapters: chapters))
    }

    func testCreditsWithPostCreditSceneAreNotSkipped() {
        let chapters = SmartPlayback.parseChapters([
            ["StartPositionTicks": 0, "Name": "Film"],
            ["StartPositionTicks": 6_000_000_000, "Name": "Credits"],
            ["StartPositionTicks": 6_300_000_000, "Name": "Scena dopo i titoli"]
        ], duration: 650)
        let action = SmartPlayback.chapterAction(at: 610, chapters: chapters)
        XCTAssertEqual(action?.label, "Vai alla scena dopo i titoli")
        XCTAssertEqual(action?.target, 630)
        XCTAssertEqual(action?.canAutoSkip, false)
    }

    func testResumeRewindsToPreviousSubtitleCue() {
        let cues = [
            SubtitleCue(start: 60, end: 63, text: "Ciao a tutti."),
            SubtitleCue(start: 63.5, end: 67, text: "Come state?")
        ]
        let target = SmartPlayback.resumeTarget(65, cues: cues)
        XCTAssertTrue(target.fromCue)
        XCTAssertEqual(target.seconds, 63.5)
        let fallback = SmartPlayback.resumeTarget(100, cues: [])
        XCTAssertFalse(fallback.fromCue)
        XCTAssertEqual(fallback.seconds, 95)
        XCTAssertEqual(SmartPlayback.resumeTarget(8, cues: []).seconds, 8)
    }

    func testLanguageMatchingAndSeriesMemory() {
        XCTAssertTrue(SmartPlayback.languageMatches(preferred: "it", available: "ita"))
        XCTAssertTrue(SmartPlayback.languageMatches(preferred: "jpn", available: "ja-JP"))
        XCTAssertFalse(SmartPlayback.languageMatches(preferred: "it", available: "eng"))
        let key = SmartPlayback.seriesMemoryKey(seriesID: nil, seriesName: "Anime")
        XCTAssertEqual(key, "trackMemory.series.name.anime")
        SmartPlayback.rememberLanguage(seriesKey: key, field: "subtitle", language: "ita")
        XCTAssertEqual(SmartPlayback.rememberedLanguage(seriesKey: key ?? "", field: "subtitle"), "ita")
        UserDefaults.standard.removeObject(forKey: "trackMemory.series.name.anime.subtitle")
    }
}
