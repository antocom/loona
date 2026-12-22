import Foundation
import XCTest
@testable import Loona

final class RadarrTests: XCTestCase {
    func testAddUsesLookupAndAvoidsDuplicateMovies() async throws {
        RadarrURLProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Key"), "secret")
            if request.url?.path == "/api/v3/movie/lookup" {
                XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "tmdb:42")
                return Self.response(request, json: #"[{"tmdbId":42,"imdbId":"tt0000042","title":"Film","year":2024}]"#)
            }
            if request.url?.path == "/api/v3/movie", request.httpMethod == "GET" {
                return Self.response(request, json: "[]")
            }
            if request.url?.path == "/api/v3/movie", request.httpMethod == "POST" {
                let body = try Self.requestBody(request)
                let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
                XCTAssertEqual(payload["rootFolderPath"] as? String, "/movies")
                XCTAssertEqual(payload["qualityProfileId"] as? Int, 3)
                XCTAssertEqual((payload["addOptions"] as? [String: Bool])?["searchForMovie"], true)
                return Self.response(request, json: #"{"id":1}"#)
            }
            XCTFail("Unexpected request: \(request)")
            return Self.response(request, status: 500, json: "{}")
        }
        defer { RadarrURLProtocol.handler = nil }
        let client = try makeClient()
        let result = try await client.addMovie(.init(title: "Film", year: 2024, tmdbID: 42, imdbID: "tt0000042"), rootFolder: "/movies", qualityProfileID: 3)
        XCTAssertEqual(result, .added)
    }

    func testAddReportsExistingMovieWithoutPosting() async throws {
        RadarrURLProtocol.handler = { request in
            if request.url?.path == "/api/v3/movie/lookup" {
                return Self.response(request, json: #"[{"tmdbId":42,"title":"Film","year":2024}]"#)
            }
            if request.url?.path == "/api/v3/movie" {
                return Self.response(request, json: #"[{"id":9,"tmdbId":42}]"#)
            }
            XCTFail("Duplicate should not be posted")
            return Self.response(request, status: 500, json: "{}")
        }
        defer { RadarrURLProtocol.handler = nil }
        let result = try await makeClient().addMovie(.init(title: "Film", year: 2024, tmdbID: 42, imdbID: nil), rootFolder: "/movies", qualityProfileID: 3)
        XCTAssertEqual(result, .alreadyPresent)
    }

    func testRejectsNonHTTPAddress() {
        XCTAssertThrowsError(try RadarrClient(address: "file:///tmp/radarr", apiKey: "secret"))
    }

    private func makeClient() throws -> RadarrClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RadarrURLProtocol.self]
        return try RadarrClient(address: "https://radarr.example", apiKey: "secret", session: URLSession(configuration: configuration))
    }

    private static func response(_ request: URLRequest, status: Int = 200, json: String) -> (HTTPURLResponse, Data) {
        (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, Data(json.utf8))
    }

    private static func requestBody(_ request: URLRequest) throws -> Data {
        if let body = request.httpBody { return body }
        let stream = try XCTUnwrap(request.httpBodyStream)
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeRawData) }
            if count == 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

private final class RadarrURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let handler = Self.handler else { throw URLError(.badServerResponse) }
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}