import XCTest
@testable import Loona

final class HandoffTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_767_225_600)

    private func sample(device: String = "other", at: Date? = nil, playing: Bool = true) -> HandoffState {
        HandoffState(itemID: "item-1", title: "Episodio", subtitle: "Serie · S01 E02",
                     position: 754.4, duration: 2400, deviceID: device,
                     deviceName: "Telefono Android", updatedAt: at ?? now, playing: playing)
    }

    func testRoundTrip() {
        let decoded = HandoffState.from(prefs: sample().prefs)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.itemID, "item-1")
        XCTAssertEqual(decoded?.title, "Episodio")
        XCTAssertEqual(decoded?.subtitle, "Serie · S01 E02")
        XCTAssertEqual(decoded?.position ?? 0, 754.4, accuracy: 0.01)
        XCTAssertEqual(decoded?.duration ?? 0, 2400, accuracy: 0.01)
        XCTAssertEqual(decoded?.deviceID, "other")
        XCTAssertEqual(decoded?.deviceName, "Telefono Android")
        XCTAssertEqual(decoded?.playing, true)
        XCTAssertEqual(decoded?.updatedAt.timeIntervalSince1970 ?? 0, now.timeIntervalSince1970, accuracy: 0.001)
    }

    func testRejectsEmptyAndMissingTimestamp() {
        XCTAssertNil(HandoffState.from(prefs: [:]))
        XCTAssertNil(HandoffState.from(prefs: ["itemId": "x", "updatedAt": "0"]))
    }

    func testOnlyShowsFreshHandoffFromAnotherDevice() {
        let active = sample()
        XCTAssertTrue(active.isActive(currentDeviceID: "this", now: now))
        XCTAssertFalse(active.isActive(currentDeviceID: "other", now: now))
        XCTAssertFalse(active.isActive(currentDeviceID: "this", now: now.addingTimeInterval(13 * 3600)))
        XCTAssertFalse(active.isActive(currentDeviceID: "this", now: now.addingTimeInterval(-2 * 3600)))
    }

    func testFinishedTitleIsHidden() {
        let finished = HandoffState(itemID: "item-2", title: "Film", subtitle: "",
                                    position: 2390, duration: 2400, deviceID: "other",
                                    deviceName: "Mac", updatedAt: now, playing: false)
        XCTAssertTrue(finished.isFinished)
        XCTAssertFalse(finished.isActive(currentDeviceID: "this", now: now))
    }

    func testClockFormatting() {
        XCTAssertEqual(HandoffIdentity.clock(0), "0:00")
        XCTAssertEqual(HandoffIdentity.clock(65), "1:05")
        XCTAssertEqual(HandoffIdentity.clock(3725), "1:02:05")
        XCTAssertEqual(HandoffIdentity.clock(.nan), "0:00")
    }
}
