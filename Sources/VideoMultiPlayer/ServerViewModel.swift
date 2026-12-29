import SwiftUI
import AppKit
import Combine
import CoreImage
import Network
import VideoMultiPlayerCore

/// Owns the mobile-access server: the enable/disable toggle, the LAN URL to
/// visit on the phone, a scannable QR code, and a live count of open
/// connections. The server is always off at launch; enabling it is explicit.
@MainActor
final class ServerViewModel: ObservableObject {

    @Published var isEnabled = false {
        didSet {
            guard oldValue != isEnabled else { return }
            isEnabled ? start() : shutdown()
        }
    }
    @Published private(set) var isRunning = false
    @Published private(set) var urlText: String?
    @Published private(set) var activeConnections = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var qrImage: NSImage?

    private var server: LocalVideoServer?
    private weak var library: LibraryViewModel?
    private var cancellables: Set<AnyCancellable> = []
    /// Port the running server bound; nil while stopped.
    private var boundPort: UInt16?
    /// Watches for interface changes (e.g. Wi-Fi reconnect with a new lease)
    /// so the shown link and QR always carry the current address.
    private var pathMonitor: NWPathMonitor?

    /// Connects the server to the library once, at app startup. Afterwards the
    /// server's library snapshot is refreshed automatically on every change.
    func attach(to library: LibraryViewModel) {
        guard self.library == nil else { return }
        self.library = library
        library.$allVideos
            .combineLatest(library.$selectedFolderURL)
            .sink { [weak self] _, _ in self?.pushLibrary() }
            .store(in: &cancellables)
    }

    func copyURLToPasteboard() {
        guard let urlText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urlText, forType: .string)
    }

    // MARK: - Lifecycle

    private func start() {
        errorMessage = nil
        let server = LocalVideoServer(
            onConnectionCount: { [weak self] count in
                Task { @MainActor in self?.activeConnections = count }
            },
            onStartResult: { [weak self] port in
                Task { @MainActor in self?.handleStartResult(port: port) }
            }
        )
        self.server = server
        pushLibrary()
        server.start()
        watchForAddressChanges()
    }

    private func shutdown() {
        pathMonitor?.cancel()
        pathMonitor = nil
        boundPort = nil
        server?.stop()
        server = nil
        isRunning = false
        urlText = nil
        qrImage = nil
        activeConnections = 0
    }

    private func handleStartResult(port: UInt16?) {
        guard isEnabled else { return }
        guard let port, let address = Self.primaryIPv4Address() else {
            errorMessage = port == nil
                ? "Couldn't open a port (8080–8082). Quit the app using it and try again."
                : "Couldn't find this Mac's network address. Connect to a Wi-Fi network and try again."
            isEnabled = false
            return
        }
        boundPort = port
        applyAddress(address)
        isRunning = true
    }

    /// Rebuilds the shown link and QR code for the given address; no-op if it
    /// hasn't changed.
    private func applyAddress(_ address: String) {
        guard let boundPort else { return }
        let text = "http://\(address):\(boundPort)"
        guard text != urlText else { return }
        urlText = text
        qrImage = QRCode.image(for: text)
    }

    /// If the Mac's LAN address changes while the server is running (Wi-Fi
    /// reconnect, new lease, …), refresh the link and QR code to match.
    private func watchForAddressChanges() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isEnabled, self.isRunning,
                      let address = Self.primaryIPv4Address() else { return }
                self.applyAddress(address)
            }
        }
        monitor.start(queue: DispatchQueue(label: "videomultiplayer.pathmonitor"))
        pathMonitor = monitor
    }

    /// Re-serves the current library state; also called automatically whenever
    /// the user opens a different folder or the library changes.
    private func pushLibrary() {
        guard let server, let library else { return }
        guard let folder = library.selectedFolderURL else {
            server.updateLibrary(folderName: "No folder", entries: [], fileMap: [:])
            return
        }
        var entries: [LocalVideoServer.LibraryEntry] = []
        var fileMap: [String: URL] = [:]
        for video in library.allVideos {
            // Relative path from the folder root; doubles as the stream id.
            let folderPath = folder.standardizedFileURL.path
            let filePath = video.url.standardizedFileURL.path
            guard filePath.hasPrefix(folderPath + "/") else { continue }
            let relative = String(filePath.dropFirst(folderPath.count + 1))
            entries.append(.init(id: relative, name: video.name, ext: video.fileExtension.lowercased()))
            fileMap[relative] = video.url
        }
        server.updateLibrary(folderName: folder.lastPathComponent, entries: entries, fileMap: fileMap)
    }

    // MARK: - Networking helpers

    /// First IPv4 address of the primary network interface (prefers en0/Wi-Fi).
    static func primaryIPv4Address() -> String? {
        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0 else { return nil }
        defer { freeifaddrs(ifaddrPtr) }

        var wifiCandidate: String?
        var anyCandidate: String?
        let interfaces = sequence(first: ifaddrPtr, next: { $0?.pointee.ifa_next }).compactMap { $0 }
        for entry in interfaces {
            let interface = entry.pointee
            guard let addr = interface.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                                     &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard status == 0 else { continue }
            let ip = String(cString: host)
            guard ip != "127.0.0.1" else { continue }
            let name = String(cString: interface.ifa_name)
            if name.hasPrefix("en") {
                if wifiCandidate == nil { wifiCandidate = ip }
                if name == "en0" { return ip }
            }
            if anyCandidate == nil { anyCandidate = ip }
        }
        return wifiCandidate ?? anyCandidate
    }
}
