import Foundation
import AppKit

@MainActor
class LibraryViewModel: ObservableObject {

    // MARK: - Published State

    @Published var allVideos: [VideoItem] = []
    @Published var selectedFolderURL: URL?
    @Published var isRandomMode: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var playbackQueue: [VideoItem] = []

    /// Changing simultaneousCount recalculates the page to keep the
    /// first visible video on screen.
    @Published var simultaneousCount: Int = 2 {
        didSet {
            guard oldValue != simultaneousCount, !playbackQueue.isEmpty else { return }
            let firstVisibleIndex = currentPage * oldValue
            let newPage = firstVisibleIndex / simultaneousCount
            currentPage = min(newPage, max(0, totalPages - 1))
        }
    }

    // MARK: - Supported Extensions

    static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "avi", "mkv", "wmv", "flv", "webm",
        "ts", "mts", "mpg", "mpeg", "3gp", "asf", "rm", "rmvb", "vob"
    ]

    // MARK: - Computed Properties

    /// Videos visible on the current page.
    var currentVideos: [VideoItem] {
        let start = currentPage * simultaneousCount
        guard start < playbackQueue.count else { return [] }
        let end = min(start + simultaneousCount, playbackQueue.count)
        return Array(playbackQueue[start..<end])
    }

    var totalPages: Int {
        guard simultaneousCount > 0, !playbackQueue.isEmpty else { return 1 }
        return (playbackQueue.count + simultaneousCount - 1) / simultaneousCount
    }

    var canGoNext: Bool { currentPage < totalPages - 1 }
    var canGoPrevious: Bool { currentPage > 0 }

    var progressText: String {
        guard !playbackQueue.isEmpty else { return "—" }
        return "Page \(currentPage + 1) of \(totalPages)"
    }

    var videoRangeText: String {
        guard !playbackQueue.isEmpty else { return "" }
        let start = currentPage * simultaneousCount + 1
        let end = min((currentPage + 1) * simultaneousCount, playbackQueue.count)
        return "Videos \(start)–\(end) of \(playbackQueue.count)"
    }

    // MARK: - Actions

    func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder containing videos"
        panel.prompt = "Select Folder"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        selectedFolderURL = url
        loadVideos(from: url)
    }

    func goNext() {
        guard canGoNext else { return }
        currentPage += 1
    }

    func goPrevious() {
        guard canGoPrevious else { return }
        currentPage -= 1
    }

    func toggleRandomMode() {
        isRandomMode.toggle()
        buildQueue()
    }

    /// Reshuffle (only in random mode). Rebuilds the full shuffled queue from scratch.
    func reshuffle() {
        guard isRandomMode else { return }
        buildQueue()
    }

    /// Navigate directly to the page containing the given video.
    func navigateTo(video: VideoItem) {
        guard let index = playbackQueue.firstIndex(where: { $0.id == video.id }) else { return }
        currentPage = index / simultaneousCount
    }

    func isCurrentlyPlaying(_ video: VideoItem) -> Bool {
        currentVideos.contains(where: { $0.id == video.id })
    }

    // MARK: - Private

    private func loadVideos(from url: URL) {
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
            )
            allVideos = contents
                .filter { Self.videoExtensions.contains($0.pathExtension.lowercased()) }
                .sorted {
                    $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
                }
                .map { VideoItem(url: $0) }
            buildQueue()
        } catch {
            print("Failed to load videos: \(error.localizedDescription)")
        }
    }

    /// Builds (or rebuilds) the playback queue. In random mode the queue is
    /// shuffled once; navigation never repeats a video within one pass.
    private func buildQueue() {
        playbackQueue = isRandomMode ? allVideos.shuffled() : allVideos
        currentPage = 0
    }
}
