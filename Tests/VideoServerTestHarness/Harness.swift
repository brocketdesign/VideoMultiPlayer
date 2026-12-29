import AppKit
import CoreImage
import Foundation
import VideoMultiPlayerCore

// Runnable test suite for the local HTTP server.
//
// This package's toolchain (Command Line Tools) ships neither XCTest nor an
// importable swift-testing, so tests run as a plain executable:
//
//     swift run VideoServerTestHarness
//
// Exits non-zero if any check fails.

private final class CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Asserts inside a throwing context; the first failure aborts the test.
private func check(_ condition: Bool, _ message: String) throws {
    guard condition else { throw CheckFailure("FAILED: \(message)") }
}

private func startServer(entries: [LocalVideoServer.LibraryEntry],
                         fileMap: [String: URL]) async throws -> (LocalVideoServer, UInt16) {
    let box = PortBox()
    let server = LocalVideoServer(
        preferredPorts: [0],
        onStartResult: { port in
            if let port { box.set(port) }
        }
    )
    // updateLibrary is queued before start(), so the data is there before the
    // first request can arrive.
    server.updateLibrary(folderName: "TestFolder", entries: entries, fileMap: fileMap)
    server.start()

    let deadline = Date().addingTimeInterval(5)
    while box.get() == nil, Date() < deadline {
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    guard let port = box.get() else {
        throw CheckFailure("server failed to bind a port")
    }
    return (server, port)
}

/// Thread-safe box for the port reported by the server's start callback.
private final class PortBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt16?

    func set(_ port: UInt16) {
        lock.lock()
        value = port
        lock.unlock()
    }

    func get() -> UInt16? {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

private func makeTempVideo(name: String, payload: Data) throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("vmp-tests-\(name)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent(name)
    try payload.write(to: url)
    return url
}

private func testRangeParsing() throws {
    try check(LocalVideoServer.parseRange("bytes=0-4", fileSize: 100) == .range(start: 0, end: 4), "basic range")
    try check(LocalVideoServer.parseRange("bytes=10-19", fileSize: 100) == .range(start: 10, end: 19), "mid range")
    // Open-ended range runs to the last byte.
    try check(LocalVideoServer.parseRange("bytes=50-", fileSize: 100) == .range(start: 50, end: 99), "open-ended range")
    // Suffix form: last N bytes.
    try check(LocalVideoServer.parseRange("bytes=-25", fileSize: 100) == .range(start: 75, end: 99), "suffix range")
    // Suffix larger than the file clamps to the whole file.
    try check(LocalVideoServer.parseRange("bytes=-500", fileSize: 100) == .range(start: 0, end: 99), "oversized suffix clamps")
    // End beyond EOF clamps.
    try check(LocalVideoServer.parseRange("bytes=90-500", fileSize: 100) == .range(start: 90, end: 99), "oversized end clamps")
    // Start past EOF is unsatisfiable.
    try check(LocalVideoServer.parseRange("bytes=100-", fileSize: 100) == .unsatisfiable, "start past EOF unsatisfiable")
    // Malformed specs answer with the whole file (nil).
    try check(LocalVideoServer.parseRange("bytes=abc", fileSize: 100) == nil, "garbage range")
    try check(LocalVideoServer.parseRange("bytes=0-5,10-15", fileSize: 100) == nil, "multi-range unsupported")
    try check(LocalVideoServer.parseRange("items=0-5", fileSize: 100) == nil, "wrong range unit")
    print("  ✓ range parsing")
}

private func testServesPageLibraryAndStreams() async throws {
    var payload = Data()
    for i in 0..<100_000 { payload.append(UInt8(truncatingIfNeeded: i % 251)) }
    let alphaURL = try makeTempVideo(name: "alpha.mp4", payload: payload)
    let betaURL = try makeTempVideo(name: "beta file.webm", payload: Data("tiny".utf8))
    defer {
        try? FileManager.default.removeItem(at: alphaURL.deletingLastPathComponent())
        try? FileManager.default.removeItem(at: betaURL.deletingLastPathComponent())
    }

    let entries = [
        LocalVideoServer.LibraryEntry(id: "alpha.mp4", name: "alpha", ext: "mp4"),
        LocalVideoServer.LibraryEntry(id: "beta file.webm", name: "beta file", ext: "webm")
    ]
    let fileMap = ["alpha.mp4": alphaURL, "beta file.webm": betaURL]
    let (server, port) = try await startServer(entries: entries, fileMap: fileMap)
    defer { server.stop() }

    let config = URLSessionConfiguration.ephemeral
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    let session = URLSession(configuration: config)
    let base = "http://127.0.0.1:\(port)"

    // Root page is served as HTML.
    let (html, htmlResponse) = try await session.data(from: URL(string: base)!)
    let htmlHTTP = try XCTUnwrapCompat(htmlResponse)
    try check(htmlHTTP.statusCode == 200, "root page status")
    try check(htmlHTTP.value(forHTTPHeaderField: "Content-Type") == "text/html; charset=utf-8", "root page content type")
    let pageSource = String(decoding: html, as: UTF8.self)
    try check(pageSource.contains("<!DOCTYPE html"), "root page is HTML")
    // The mobile player's headline features must survive page edits.
    try check(pageSource.contains("id=\"modeBtn\""), "page has the play-mode (loop/order/shuffle) button")
    try check(pageSource.contains("makeFeedItem"), "page builds the single-video feed items")
    try check(pageSource.contains("scroll-snap-type:y mandatory"), "feed snaps to full-screen pages")
    try check(pageSource.contains("id=\"revealBtn\""), "page has the floating show-controls button")
    try check(pageSource.contains(".ov .lock{"), "page has per-card lock buttons")
    try check(pageSource.contains("function attachOverlay("), "page uses the tap-to-show player overlay")
    try check(!pageSource.contains("setAttribute('controls'"), "videos have no native overlay controls")
    try check(pageSource.contains("id=\"multiPlay\""), "page can launch several videos at once")

    // Library JSON.
    let (json, jsonResponse) = try await session.data(from: URL(string: base + "/api/library")!)
    let jsonHTTP = try XCTUnwrapCompat(jsonResponse)
    try check(jsonHTTP.statusCode == 200, "library status")
    struct Library: Decodable {
        let folder: String
        let videos: [LocalVideoServer.LibraryEntry]
    }
    let library = try JSONDecoder().decode(Library.self, from: json)
    try check(library.folder == "TestFolder", "library folder name")
    try check(library.videos.map(\.id) == ["alpha.mp4", "beta file.webm"], "library entries")
    print("  ✓ page + library JSON")

    // Byte range request.
    var rangeRequest = URLRequest(url: URL(string: base + "/stream/alpha.mp4")!)
    rangeRequest.setValue("bytes=10-19", forHTTPHeaderField: "Range")
    let (chunk, chunkResponse) = try await session.data(for: rangeRequest)
    let chunkHTTP = try XCTUnwrapCompat(chunkResponse)
    try check(chunkHTTP.statusCode == 206, "range status 206")
    try check(chunkHTTP.value(forHTTPHeaderField: "Content-Range") == "bytes 10-19/100000", "content-range header")
    try check(chunk == payload.subdata(in: 10..<20), "range payload bytes")
    print("  ✓ byte-range streaming")

    // Full download matches the file byte for byte.
    let (full, fullResponse) = try await session.data(from: URL(string: base + "/stream/alpha.mp4")!)
    try check((fullResponse as? HTTPURLResponse)?.statusCode == 200, "full download status")
    try check(full == payload, "full download payload")
    print("  ✓ full download (\(full.count) bytes)")

    // Filename with spaces round-trips through percent-encoding.
    let betaEncoded = "beta file.webm".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
    let (beta, betaResponse) = try await session.data(from: URL(string: base + "/stream/" + betaEncoded)!)
    try check((betaResponse as? HTTPURLResponse)?.statusCode == 200, "percent-encoded name status")
    try check(beta == Data("tiny".utf8), "percent-encoded name payload")
    print("  ✓ percent-encoded filenames")

    // HEAD reports length without a body.
    var headRequest = URLRequest(url: URL(string: base + "/stream/alpha.mp4")!)
    headRequest.httpMethod = "HEAD"
    let (_, headResponse) = try await session.data(for: headRequest)
    let headHTTP = try XCTUnwrapCompat(headResponse)
    try check(headHTTP.statusCode == 200, "HEAD status")
    try check(headHTTP.expectedContentLength == Int64(payload.count), "HEAD content length")
    print("  ✓ HEAD request")

    // Path traversal never escapes the library.
    let (missing, missingResponse) = try await session.data(
        from: URL(string: base + "/stream/..%2F..%2F..%2Fetc%2Fpasswd")!)
    try check((missingResponse as? HTTPURLResponse)?.statusCode == 404, "traversal 404")
    try check(missing == Data("Not found".utf8), "traversal body")

    // Unknown paths 404.
    let (_, notFoundResponse) = try await session.data(from: URL(string: base + "/nope")!)
    try check((notFoundResponse as? HTTPURLResponse)?.statusCode == 404, "unknown path 404")
    print("  ✓ 404 handling (unknown paths + traversal)")
}

private func testLibraryPushAfterStartIsVisibleImmediately() async throws {
    let payload = Data("abcdef".utf8)
    let fileURL = try makeTempVideo(name: "late.mp4", payload: payload)
    defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }

    let (server, port) = try await startServer(entries: [], fileMap: [:])
    defer { server.stop() }

    let config = URLSessionConfiguration.ephemeral
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    let session = URLSession(configuration: config)
    let base = "http://127.0.0.1:\(port)"

    // Library is empty at first.
    let (emptyJSON, _) = try await session.data(from: URL(string: base + "/api/library")!)
    try check(emptyJSON.contains("\"videos\":[]".utf8), "library starts empty")

    // Push new content and see it right away.
    server.updateLibrary(
        folderName: "TestFolder",
        entries: [.init(id: "late.mp4", name: "late", ext: "mp4")],
        fileMap: ["late.mp4": fileURL]
    )
    // updateLibrary is async on the server queue; retry briefly until visible.
    var sawVideo = false
    for _ in 0..<50 {
        let (json, _) = try await session.data(from: URL(string: base + "/api/library")!)
        if json.contains("late.mp4".utf8) {
            sawVideo = true
            break
        }
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    try check(sawVideo, "pushed library becomes visible")

    let (body, response) = try await session.data(from: URL(string: base + "/stream/late.mp4")!)
    try check((response as? HTTPURLResponse)?.statusCode == 200, "pushed file status")
    try check(body == payload, "pushed file payload")
    print("  ✓ library push after start")
}

// URLSession response downcast helper with a clear message.
private func XCTUnwrapCompat(_ response: URLResponse?) throws -> HTTPURLResponse {
    guard let http = response as? HTTPURLResponse else {
        throw CheckFailure("expected HTTPURLResponse, got \(String(describing: response))")
    }
    return http
}

// MARK: - QR code

/// Reads the QR payload out of an image with CoreImage's detector — the same
/// job a phone camera does when scanning the sidebar QR code.
private func decodeQRText(of image: NSImage) throws -> String? {
    guard let tiff = image.tiffRepresentation,
          let ciImage = CIImage(data: tiff) else {
        throw CheckFailure("QR image has no CIImage representation")
    }
    guard let detector = CIDetector(ofType: CIDetectorTypeQRCode,
                                    context: nil,
                                    options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]) else {
        throw CheckFailure("could not create the QR detector")
    }
    let features = detector.features(in: ciImage)
    return features.compactMap { ($0 as? CIQRCodeFeature)?.messageString }.first
}

private func testQREncodesServerAddress() throws {
    let address = "http://192.168.1.42:8081"
    guard let image = QRCode.image(for: address) else {
        throw CheckFailure("QR generation failed")
    }
    guard let decoded = try decodeQRText(of: image) else {
        throw CheckFailure("Vision found no barcode in the generated QR image")
    }
    try check(decoded == address, "QR payload equals the server address (\(decoded))")
    print("  ✓ QR code decodes back to the server address")
}

@main
struct HarnessMain {
    static func main() async {
        print("VideoServerTestHarness")
        do {
            try testRangeParsing()
            try testQREncodesServerAddress()
            try await testServesPageLibraryAndStreams()
            try await testLibraryPushAfterStartIsVisibleImmediately()
        } catch {
            print(error)
            exit(1)
        }
        print("All checks passed.")
    }
}
