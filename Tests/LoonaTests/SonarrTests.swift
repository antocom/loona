import Foundation
import XCTest
@testable import Loona

final class SonarrTests: XCTestCase {
    func testAddUsesImdbLookupAndSearchesForMissingEpisodes() async throws {
        SonarrURLProtocol.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Api-Key"), "secret")
            if request.url?.path == "/api/v3/series/lookup" {
                XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "imdb:tt7654321")
                return Self.response(request, json: #"[{"tvdbId":765,"imdbId":"tt7654321","title":"Serie","year":2024,"seriesType":"standard"}]"#)
            }
            if request.url?.path == "/api/v3/series", request.httpMethod == "GET" {
                XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "765")
                return Self.response(request, json: "[]")
            }
            if request.url?.path == "/api/v3/series", request.httpMethod == "POST" {
                let body = try Self.requestBody(request)
                let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
                XCTAssertEqual(payload["rootFolderPath"] as? String, "/tv")
                XCTAssertEqual(payload["qualityProfileId"] as? Int, 2)
                XCTAssertEqual(payload["seasonFolder"] as? Bool, true)
                XCTAssertEqual((payload["addOptions"] as? [String: Bool])?["searchForMissingEpisodes"], true)
                return Self.response(request, json: #"{"id":1}"#)
            }
            XCTFail("Unexpected request: \(request)")
            return Self.response(request, status: 500, json: "{}")
        }
        defer { SonarrURLProtocol.handler = nil }
        let client = try makeClient()
        let result = try await client.addSeries(.init(title: "Serie", year: 2024, tvdbID: nil, imdbID: "tt7654321"),
                                                rootFolder: "/tv", qualityProfileID: 2)
        XCTAssertEqual(result, .added)
    }

    func testAddReportsExistingSeriesWithoutPosting() async throws {
        SonarrURLProtocol.handler = { request in
            if request.url?.path == "/api/v3/series/lookup" {
                return Self.response(request, json: #"[{"tvdbId":765,"imdbId":"tt7654321","title":"Serie","year":2024}]"#)
            }
            if request.url?.path == "/api/v3/series" {
                return Self.response(request, json: #"[{"id":9,"tvdbId":765}]"#)
            }
            XCTFail("Duplicate should not be posted")
            return Self.response(request, status: 500, json: "{}")
        }
        defer { SonarrURLProtocol.handler = nil }
        let result = try await makeClient().addSeries(.init(title: "Serie", year: 2024, tvdbID: 765, imdbID: nil),
                                                      rootFolder: "/tv", qualityProfileID: 2)
        XCTAssertEqual(result, .alreadyPresent)
    }

    func testRejectsNonHTTPAddress() {
        XCTAssertThrowsError(try SonarrClient(address: "file:///tmp/sonarr", apiKey: "secret"))
    }

    private func makeClient() throws -> SonarrClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SonarrURLProtocol.self]
        return try SonarrClient(address: "https://sonarr.example", apiKey: "secret", session: URLSession(configuration: configuration))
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

private final class SonarrURLProtocol: URLProtocol {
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