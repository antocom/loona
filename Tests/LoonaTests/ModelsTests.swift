import XCTest
@testable import Loona

final class ModelsTests: XCTestCase {
    func testRemoteItemDecoding() throws {
        let json = """
        {"Id":"123","Name":"Film","Type":"Movie","ProductionYear":2024,
         "ImageTags":{"Primary":"abc"},"RunTimeTicks":100000000,
         "UserData":{"PlaybackPositionTicks":50000000,"Played":false}}
        """
        let remote = try JSONDecoder().decode(RemoteItem.self, from: Data(json.utf8)).item
        XCTAssertEqual(remote.id, "123")
        XCTAssertEqual(remote.kind, "Movie")
        XCTAssertEqual(remote.position, 50_000_000)
        XCTAssertTrue(remote.isRemote)
        XCTAssertFalse(remote.watched)
    }

    func testLocalItemRoundTrip() throws {
        let item = MediaItem(id: "local", title: "Video", kind: "Video", filePath: "/tmp/video.mp4")
        let data = try JSONEncoder().encode(item)
        let restored = try JSONDecoder().decode(MediaItem.self, from: data)
        XCTAssertEqual(item, restored)
        XCTAssertFalse(restored.isRemote)
    }

    func testVideoDiscovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["movie.MP4", "notes.txt"] {
            try Data().write(to: root.appendingPathComponent(name))
        }
        XCTAssertEqual(AppStore.videoFiles(in: [root]).map(\.lastPathComponent), ["movie.MP4"])
    }
}
