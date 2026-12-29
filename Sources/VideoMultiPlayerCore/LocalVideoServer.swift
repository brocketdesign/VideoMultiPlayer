import Foundation
import Network

/// Minimal HTTP server that exposes the video library to phones and tablets
/// on the local network.
///
/// Supports GET/HEAD, keep-alive and byte-range requests (mobile browsers
/// refuse to stream video without range support). The library is pushed in
/// from outside via `updateLibrary`, so the server never touches the app's
/// model directly and can run — and be tested — standalone.
public final class LocalVideoServer: @unchecked Sendable {

    public struct LibraryEntry: Codable, Sendable {
        public let id: String
        public let name: String
        public let ext: String

        public init(id: String, name: String, ext: String) {
            self.id = id
            self.name = name
            self.ext = ext
        }
    }

    private struct LibraryResponse: Codable {
        let folder: String
        let videos: [LibraryEntry]
    }

    /// Called on the server's internal queue whenever the open-connection count changes.
    public typealias ConnectionCountHandler = @Sendable (Int) -> Void
    /// Called on the server's internal queue with the bound port, or nil if every candidate port failed.
    public typealias StartHandler = @Sendable (UInt16?) -> Void

    private static let chunkSize = 256 * 1024
    /// Keep-alive connections are closed after this much inactivity.
    private static let idleTimeout: TimeInterval = 180
    private static let headerTerminator = Data("\r\n\r\n".utf8)

    private let queue = DispatchQueue(label: "videomultiplayer.http")
    private let onConnectionCount: ConnectionCountHandler
    private let onStartResult: StartHandler

    private var listener: NWListener?
    /// Keyed by object identity — NWConnection is a class without Hashable conformance.
    private var connections: [ObjectIdentifier: ConnState] = [:]
    private var portsToTry: [UInt16] = []
    private var stopped = false

    // Library state, confined to `queue`.
    private var folderName = "No folder"
    private var entries: [LibraryEntry] = []
    private var fileMap: [String: URL] = [:]

    /// Per-connection bookkeeping, confined to `queue`.
    private final class ConnState {
        let connection: NWConnection
        var buffer = Data()
        var responding = false
        var idleTimer: DispatchWorkItem?

        init(connection: NWConnection) {
            self.connection = connection
        }
    }

    public init(preferredPorts: [UInt16] = [8080, 8081, 8082],
         onConnectionCount: @escaping ConnectionCountHandler = { _ in },
         onStartResult: @escaping StartHandler = { _ in }) {
        self.portsToTry = preferredPorts
        self.onConnectionCount = onConnectionCount
        self.onStartResult = onStartResult
    }

    // MARK: - Lifecycle

    public func start() {
        queue.async { [self] in openListener() }
    }

    public func stop() {
        queue.async { [self] in
            stopped = true
            listener?.stateUpdateHandler = nil
            listener?.newConnectionHandler = nil
            listener?.cancel()
            listener = nil
            for (_, state) in connections {
                state.idleTimer?.cancel()
                state.connection.stateUpdateHandler = nil
                state.connection.cancel()
            }
            let dropped = connections.count
            connections.removeAll()
            if dropped > 0 { onConnectionCount(0) }
        }
    }

    /// Push the current library into the server; call whenever it changes.
    public func updateLibrary(folderName: String, entries: [LibraryEntry], fileMap: [String: URL]) {
        queue.async { [self] in
            self.folderName = folderName
            self.entries = entries
            self.fileMap = fileMap
        }
    }

    // MARK: - Listener

    private func openListener() {
        stopped = false
        guard !portsToTry.isEmpty else {
            onStartResult(nil)
            return
        }
        let port = portsToTry.removeFirst()
        guard let listener = try? NWListener(using: NWParameters.tcp,
                                             on: NWEndpoint.Port(rawValue: port) ?? .any) else {
            openListener()  // bad port spec — try the next candidate
            return
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.onStartResult(self.listener?.port?.rawValue)
            case .failed:
                guard !self.stopped else { return }
                self.listener?.stateUpdateHandler = nil
                self.listener?.cancel()
                self.listener = nil
                self.openListener()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        self.listener = listener
        listener.start(queue: queue)
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        connections[ObjectIdentifier(connection)] = ConnState(connection: connection)
        publishCount()
        scheduleIdle(connection)
        connection.stateUpdateHandler = { [weak self] newState in
            switch newState {
            case .failed, .cancelled:
                self?.drop(connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
        receiveLoop(connection)
    }

    private func drop(_ connection: NWConnection) {
        guard connections.removeValue(forKey: ObjectIdentifier(connection)) != nil else { return }
        connection.stateUpdateHandler = nil
        connection.cancel()
        publishCount()
    }

    private func publishCount() {
        onConnectionCount(connections.count)
    }

    private func scheduleIdle(_ connection: NWConnection) {
        guard let state = connections[ObjectIdentifier(connection)] else { return }
        state.idleTimer?.cancel()
        let item = DispatchWorkItem { [weak self, weak connection] in
            guard let self, let connection, self.connections[ObjectIdentifier(connection)] != nil else { return }
            self.drop(connection)
        }
        state.idleTimer = item
        queue.asyncAfter(deadline: .now() + Self.idleTimeout, execute: item)
    }

    private func receiveLoop(_ connection: NWConnection) {
        guard connections[ObjectIdentifier(connection)] != nil else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, let state = self.connections[ObjectIdentifier(connection)] else { return }
            if let data, !data.isEmpty {
                state.buffer.append(data)
            }
            if error != nil || isComplete {
                // Client hung up; still answer anything fully buffered, then close.
                self.parseBuffered(connection, forceClose: true)
            } else {
                self.parseBuffered(connection, forceClose: false)
                if let state = self.connections[ObjectIdentifier(connection)], !state.responding {
                    self.receiveLoop(connection)
                }
            }
        }
    }

    /// Responds to the first complete request in the buffer, if there is one.
    private func parseBuffered(_ connection: NWConnection, forceClose: Bool) {
        guard let state = connections[ObjectIdentifier(connection)], !state.responding else { return }
        guard let headerRange = state.buffer.range(of: Self.headerTerminator) else {
            if forceClose || state.buffer.count > 1_048_576 {
                drop(connection)
            }
            return
        }
        state.responding = true
        let headData = state.buffer.subdata(in: state.buffer.startIndex..<headerRange.lowerBound)
        state.buffer.removeSubrange(state.buffer.startIndex..<headerRange.upperBound)
        parseAndRoute(connection, head: String(decoding: headData, as: UTF8.self), forceClose: forceClose)
    }

    /// Called when a response has been fully handed to the transport.
    private func finishResponse(_ connection: NWConnection) {
        guard let state = connections[ObjectIdentifier(connection)] else { return }
        state.responding = false
        scheduleIdle(connection)
        parseBuffered(connection, forceClose: false)
        if let state = connections[ObjectIdentifier(connection)], !state.responding {
            receiveLoop(connection)
        }
    }

    private func closeOrContinue(_ connection: NWConnection, closeAfter: Bool) {
        if closeAfter {
            connection.cancel()
            drop(connection)
        } else {
            finishResponse(connection)
        }
    }

    // MARK: - Request routing

    private func parseAndRoute(_ connection: NWConnection, head: String, forceClose: Bool) {
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.isEmpty ? "" : lines.removeFirst()
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            return respond(connection, status: "400 Bad Request", contentType: "text/plain",
                           body: Data("Bad request".utf8), headOnly: false, closeAfter: true)
        }
        let method = parts[0].uppercased()
        let target = String(parts[1])
        let path = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? target
        let closeAfter = forceClose || headers["connection"]?.lowercased() == "close"
        let headOnly = method == "HEAD"

        guard method == "GET" || method == "HEAD" else {
            return respond(connection, status: "405 Method Not Allowed", contentType: "text/plain",
                           body: Data("Method not allowed".utf8), headOnly: headOnly, closeAfter: true)
        }

        if path == "/" || path == "/index.html" {
            respond(connection, status: "200 OK", contentType: "text/html; charset=utf-8",
                    body: Data(WebPage.html.utf8), headOnly: headOnly,
                    extraHeaders: ["Cache-Control": "no-store"], closeAfter: closeAfter)
        } else if path == "/api/library" {
            let data = (try? JSONEncoder().encode(LibraryResponse(folder: folderName, videos: entries))) ?? Data("{}".utf8)
            respond(connection, status: "200 OK", contentType: "application/json",
                    body: data, headOnly: headOnly,
                    extraHeaders: ["Cache-Control": "no-store"], closeAfter: closeAfter)
        } else if path.hasPrefix("/stream/") {
            let encoded = String(path.dropFirst("/stream/".count))
            let id = encoded.removingPercentEncoding ?? encoded
            guard let url = fileMap[id] else {
                return respond(connection, status: "404 Not Found", contentType: "text/plain",
                               body: Data("Not found".utf8), headOnly: headOnly, closeAfter: closeAfter)
            }
            streamFile(connection, url: url, headOnly: headOnly, rangeHeader: headers["range"], closeAfter: closeAfter)
        } else {
            respond(connection, status: "404 Not Found", contentType: "text/plain",
                    body: Data("Not found".utf8), headOnly: headOnly, closeAfter: closeAfter)
        }
    }

    private func respond(_ connection: NWConnection,
                         status: String,
                         contentType: String,
                         body: Data,
                         headOnly: Bool,
                         extraHeaders: [String: String] = [:],
                         closeAfter: Bool = false) {
        var headers = extraHeaders
        headers["Content-Type"] = contentType
        headers["Content-Length"] = String(body.count)
        var payload = Data(makeHead(status, headers, keepAlive: !closeAfter).utf8)
        if !headOnly {
            payload.append(body)
        }
        connection.send(content: payload, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            if error != nil {
                self.drop(connection)
            } else {
                self.closeOrContinue(connection, closeAfter: closeAfter)
            }
        })
    }

    // MARK: - File streaming

    private func streamFile(_ connection: NWConnection, url: URL, headOnly: Bool,
                            rangeHeader: String?, closeAfter: Bool) {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let sizeNumber = attrs?[.size] as? NSNumber else {
            return respond(connection, status: "404 Not Found", contentType: "text/plain",
                           body: Data("Not found".utf8), headOnly: headOnly, closeAfter: closeAfter)
        }
        let fileSize = sizeNumber.int64Value

        var status = "200 OK"
        var start: Int64 = 0
        var end = fileSize - 1
        var partial = false
        if let rangeHeader {
            switch Self.parseRange(rangeHeader, fileSize: fileSize) {
            case .some(.range(let rangeStart, let rangeEnd)):
                start = rangeStart
                end = rangeEnd
                partial = true
                status = "206 Partial Content"
            case .some(.unsatisfiable):
                return respond(connection, status: "416 Range Not Satisfiable", contentType: "text/plain",
                               body: Data(), headOnly: headOnly,
                               extraHeaders: ["Content-Range": "bytes */\(fileSize)"], closeAfter: closeAfter)
            case .none:
                break  // malformed header → serve the whole file
            }
        }

        var headers = [
            "Accept-Ranges": "bytes",
            "Content-Length": String(max(0, end - start + 1)),
            "Content-Type": Self.mimeType(for: url.pathExtension)
        ]
        if partial {
            headers["Content-Range"] = "bytes \(start)-\(end)/\(fileSize)"
        }
        let headData = Data(makeHead(status, headers, keepAlive: !closeAfter).utf8)

        guard !headOnly, fileSize > 0 else {
            connection.send(content: headData, completion: .contentProcessed { [weak self] error in
                guard let self else { return }
                if error != nil {
                    self.drop(connection)
                } else {
                    self.closeOrContinue(connection, closeAfter: closeAfter)
                }
            })
            return
        }

        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return respond(connection, status: "500 Internal Server Error", contentType: "text/plain",
                           body: Data("Cannot read file".utf8), headOnly: false, closeAfter: closeAfter)
        }
        if start > 0 {
            handle.seek(toFileOffset: UInt64(start))
        }
        let remaining = end - start + 1
        connection.send(content: headData, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            guard error == nil else {
                try? handle.close()
                self.drop(connection)
                return
            }
            self.streamChunks(connection, handle, remaining: remaining, closeAfter: closeAfter)
        })
    }

    /// Streams the file in fixed-size chunks so even a full-file request never
    /// loads more than one chunk into memory.
    private func streamChunks(_ connection: NWConnection, _ handle: FileHandle, remaining: Int64, closeAfter: Bool) {
        guard remaining > 0, connection.state == .ready, connections[ObjectIdentifier(connection)] != nil else {
            try? handle.close()
            if connections[ObjectIdentifier(connection)] != nil {
                closeOrContinue(connection, closeAfter: closeAfter)
            }
            return
        }
        scheduleIdle(connection)
        let chunk = handle.readData(ofLength: Int(min(Int64(Self.chunkSize), remaining)))
        guard !chunk.isEmpty else {
            try? handle.close()
            closeOrContinue(connection, closeAfter: closeAfter)
            return
        }
        let rest = remaining - Int64(chunk.count)
        connection.send(content: chunk, completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            if error != nil {
                try? handle.close()
                self.drop(connection)
                return
            }
            if rest > 0 {
                self.streamChunks(connection, handle, remaining: rest, closeAfter: closeAfter)
            } else {
                try? handle.close()
                self.closeOrContinue(connection, closeAfter: closeAfter)
            }
        })
    }

    // MARK: - Helpers

    private func makeHead(_ status: String, _ headers: [String: String], keepAlive: Bool) -> String {
        var out = "HTTP/1.1 \(status)\r\n"
        for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
            out += "\(key): \(value)\r\n"
        }
        out += "Connection: \(keepAlive ? "keep-alive" : "close")\r\n\r\n"
        return out
    }

    public enum ParsedRange: Equatable {
        case range(start: Int64, end: Int64)
        case unsatisfiable
    }

    /// Parses a `Range: bytes=…` header. Returns nil for malformed or
    /// multi-range specs (which we answer with the whole file, as the spec allows).
    public static func parseRange(_ header: String, fileSize: Int64) -> ParsedRange? {
        guard header.lowercased().hasPrefix("bytes=") else { return nil }
        let spec = header.dropFirst(6).trimmingCharacters(in: .whitespaces)
        guard !spec.contains(",") else { return nil }
        let parts = spec.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let startString = parts[0].trimmingCharacters(in: .whitespaces)
        let endString = parts[1].trimmingCharacters(in: .whitespaces)
        guard fileSize > 0 else { return .unsatisfiable }

        if startString.isEmpty {
            // Suffix form: last N bytes.
            guard let length = Int64(endString), length > 0 else { return nil }
            let clamped = min(length, fileSize)
            return .range(start: fileSize - clamped, end: fileSize - 1)
        }
        guard let start = Int64(startString) else { return nil }
        guard start < fileSize else { return .unsatisfiable }
        let end: Int64
        if endString.isEmpty {
            end = fileSize - 1
        } else {
            guard let requested = Int64(endString), requested >= start else { return nil }
            end = min(requested, fileSize - 1)
        }
        return .range(start: start, end: end)
    }

    public static func mimeType(for pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "mp4": return "video/mp4"
        case "m4v": return "video/x-m4v"
        case "mov": return "video/quicktime"
        case "webm": return "video/webm"
        case "mkv": return "video/x-matroska"
        case "avi": return "video/x-msvideo"
        case "ts", "mts": return "video/mp2t"
        case "mpg", "mpeg": return "video/mpeg"
        case "3gp": return "video/3gpp"
        case "wmv", "asf": return "video/x-ms-wmv"
        case "flv": return "video/x-flv"
        default: return "application/octet-stream"
        }
    }
}
