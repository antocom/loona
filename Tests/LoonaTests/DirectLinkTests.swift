import XCTest
@testable import Loona

final class DirectLinkTests: XCTestCase {
    func testAcceptsHttpAndHttpsLinks() {
        XCTAssertEqual(DirectLink.parse("  https://example.com/video.mp4 " )?.absoluteString,
                       "https://example.com/video.mp4")
        XCTAssertEqual(DirectLink.parse("http://example.com/live/index.m3u8")?.host, "example.com")
    }

    func testRejectsInvalidLinks() {
        XCTAssertNil(DirectLink.parse(""))
        XCTAssertNil(DirectLink.parse("   "))
        XCTAssertNil(DirectLink.parse("ftp://example.com/video.mp4"))
        XCTAssertNil(DirectLink.parse("file:///tmp/video.mp4"))
        XCTAssertNil(DirectLink.parse("https://"))
        XCTAssertNil(DirectLink.parse("non un link"))
    }

    func testTitleAndItemFromLink() {
        let url = DirectLink.parse("https://example.com/film/Vacanze%20estive.mp4")!
        let item = DirectLink.item(for: url)
        XCTAssertEqual(item.title, "Vacanze estive.mp4")
        XCTAssertEqual(item.directURL, url.absoluteString)
        XCTAssertEqual(item.kind, "Video")
        XCTAssertFalse(item.isRemote)
        XCTAssertEqual(DirectLink.title(for: URL(string: "https://example.com/")!), "example.com")
    }

    func testRecentLinksAreUniqueAndLimited() {
        let defaults = UserDefaults(suiteName: "DirectLinkTests")!
        defaults.removePersistentDomain(forName: "DirectLinkTests")
        for index in 0..<12 {
            DirectLink.remember("https://example.com/\(index).mp4", defaults: defaults)
        }
        DirectLink.remember("https://example.com/5.mp4", defaults: defaults)
        let list = DirectLink.recent(from: defaults)
        XCTAssertEqual(list.count, DirectLink.limit)
        XCTAssertEqual(list.first, "https://example.com/5.mp4")
        XCTAssertEqual(Set(list).count, list.count)
        defaults.removePersistentDomain(forName: "DirectLinkTests")
    }
}
