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
    func testSeriesNavigationAndEpisodeOrder() throws {
        let series = MediaItem(id: "s", title: "Serie", kind: "Series")
        let season = MediaItem(id: "s2", title: "Stagione 2", kind: "Season", seriesID: "s", index: 2)
        let first = MediaItem(id: "s1", title: "Stagione 1", kind: "Season", parentID: "s", index: 1)
        let episode2 = MediaItem(id: "e2", title: "Secondo", kind: "Episode", seasonID: "s1", index: 2)
        let episode1 = MediaItem(id: "e1", title: "Primo", kind: "Episode", seasonID: "s1", index: 1)
        let other = MediaItem(id: "m", title: "Film", kind: "Movie")
        let catalog = [episode2, other, season, series, episode1, first]
        XCTAssertEqual(LibraryCatalog.children(of: series, in: catalog).map(\.id), ["s1", "s2"])
        XCTAssertEqual(LibraryCatalog.children(of: first, in: catalog).map(\.id), ["e1", "e2"])
        XCTAssertTrue(LibraryCatalog.children(of: other, in: catalog).isEmpty)
    }

    func testDeletingItemRemovesItsChildren() {
        let movie = MediaItem(id: "m", title: "Film", kind: "Movie")
        let series = MediaItem(id: "s", title: "Serie", kind: "Series")
        let season = MediaItem(id: "s1", title: "Stagione", kind: "Season", seriesID: "s", parentID: "s")
        let episode = MediaItem(id: "e1", title: "Episodio", kind: "Episode", seriesID: "s", seasonID: "s1")
        let library = [movie, series, season, episode]
        XCTAssertEqual(LibraryCatalog.removing(movie, from: library).map(\.id), ["s", "s1", "e1"])
        XCTAssertTrue(LibraryCatalog.removing(series, from: library).map(\.id).contains("m"))
        XCTAssertEqual(LibraryCatalog.removing(series, from: library).count, 1)
    }

    func testEpisodeMetadataDecoding() throws {
        let json = """
        {"Id":"e","Name":"Episodio","Type":"Episode","SeriesId":"s","SeasonId":"t",
         "SeriesName":"Serie","IndexNumber":3,"ParentIndexNumber":2}
        """
        let episode = try JSONDecoder().decode(RemoteItem.self, from: Data(json.utf8)).item
        XCTAssertEqual(episode.seriesID, "s")
        XCTAssertEqual(episode.seasonID, "t")
        XCTAssertEqual(episode.subtitle, "Serie · S02 E03")
    }

    func testArtworkMetadataDecoding() throws {
        let json = """
        {"Id":"episode","Name":"Episodio","Type":"Episode",
         "ImageTags":{"Primary":"poster"},
         "ParentLogoItemId":"series","ParentLogoImageTag":"logo",
         "ParentBackdropItemId":"series","ParentBackdropImageTags":["backdrop"]}
        """
        let item = try JSONDecoder().decode(RemoteItem.self, from: Data(json.utf8)).item
        XCTAssertEqual(item.logoTag, "logo")
        XCTAssertEqual(item.logoItemID, "series")
        XCTAssertEqual(item.backdropItemID, "series")
        XCTAssertEqual(item.hasBackdrop, true)
    }

    func testPersonArtworkTagDecoding() throws {
        let json = """
        {"Id":"person","Name":"Persona","PrimaryImageTag":"portrait"}
        """
        let person = try JSONDecoder().decode(EmbyPerson.self, from: Data(json.utf8))
        XCTAssertEqual(person.PrimaryImageTag, "portrait")
    }

}
