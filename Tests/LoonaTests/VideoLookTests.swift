import XCTest
@testable import Loona

final class VideoLookTests: XCTestCase {
    func testStandardLookHasNoFilters() {
        let look = VideoLook.lookup("standard")
        XCTAssertTrue(look.isDefault)
        XCTAssertTrue(look.filters.isEmpty)
    }

    func testUnknownLookFallsBackToStandard() {
        XCTAssertEqual(VideoLook.lookup("missing").id, "standard")
        XCTAssertEqual(VideoLook.lookup(nil).id, "standard")
        XCTAssertEqual(VideoLook.lookup("noir").name, "Bianco e nero")
    }

    func testPresetsCoverColourAndTone() {
        let vivid = VideoLook.lookup("vivid")
        XCTAssertGreaterThan(vivid.saturation, 1)
        XCTAssertTrue(vivid.filters.contains { $0.name == "CIColorControls" })
        let noir = VideoLook.lookup("noir")
        XCTAssertEqual(noir.saturation, 0)
        let cinema = VideoLook.lookup("cinema")
        XCTAssertTrue(cinema.filters.contains { $0.name == "CIColorMatrix" })
        let night = VideoLook.lookup("night")
        XCTAssertLessThan(night.brightness, 0)
        XCTAssertLessThan(night.warmth, 0)
    }
}
