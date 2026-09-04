import Foundation
import AppKit
import AVFoundation

@MainActor
class LibraryViewModel: ObservableObject {

    // MARK: - Published State

    @Published var allVideos: [VideoItem] = []
    @Published var selectedFolderURL: URL?
    @Published var isRandomMode: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var playbackQueue: [VideoItem] = []
    /// Per-cell advancement: how many videos each lane has advanced past its
    /// page position. Lets one finished video move on without disturbing the others.
    @Published private(set) var laneOffsets: [Int] = []
    /// Lane currently expanded via its focus button; nil = no focus.
    @Published var focusedLane: Int? = nil
    /// Video shown in the preview overlay (sidebar click); nil = closed.
    @Published var previewVideo: VideoItem?
    /// True while a floating always-on-top video window is open.
    @Published private(set) var isFloating: Bool = false
    private var floatingController: FloatingVideoController?
    /// Cached width/height ratio per video URL, loaded asynchronously.
    @Published private(set) var aspectCache: [URL: CGFloat] = [:]
    private var aspectLoadsInFlight: Set<URL> = []
    private static let lastFolderKey = "lastSelectedFolderPath"

    init() {
        restoreLastFolder()
    }

    /// Changing simultaneousCount recalculates the page to keep the
    /// first visible video on screen.
    @Published var simultaneousCount: Int = 2 {
        didSet {
            guard oldValue != simultaneousCount, !playbackQueue.isEmpty else { return }
            let firstVisibleIndex = currentPage * oldValue
            let newPage = firstVisibleIndex / simultaneousCount
            currentPage = min(newPage, max(0, totalPages - 1))
            resetLaneOffsets()
        }
    }

    // MARK: - Supported Extensions

    static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "avi", "mkv", "wmv", "flv", "webm",
        "ts", "mts", "mpg", "mpeg", "3gp", "asf", "rm", "rmvb", "vob"
    ]

    // MARK: - Computed Properties

    /// Videos visible on the current page. A cell (lane) that has advanced
    /// past its page position shows the next queue video for that lane;
    /// nil means the lane has run out of videos.
    var currentVideos: [VideoItem?] {
        let count = max(1, simultaneousCount)
        guard !playbackQueue.isEmpty else { return [] }
        return (0..<count).map { lane in
            let offset = lane < laneOffsets.count ? laneOffsets[lane] : 0
            let index = currentPage * count + lane + offset * count
            return index < playbackQueue.count ? playbackQueue[index] : nil
        }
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
        UserDefaults.standard.set(url.path, forKey: Self.lastFolderKey)
        loadVideos(from: url)
    }

    func goNext(wrap: Bool = false) {
        if canGoNext {
            currentPage += 1
            resetLaneOffsets()
        } else if wrap && UserDefaults.standard.bool(forKey: PlaybackSettings.wrapAroundKey) == true {
            currentPage = 0
            resetLaneOffsets()
        }
    }

    /// Called when one video reaches its end: only that cell moves on to its
    /// next video in the queue; the other cells keep playing undisturbed.
    func videoDidFinish(lane: Int) {
        let count = max(1, simultaneousCount)
        guard lane >= 0, lane < count, !playbackQueue.isEmpty else { return }
        while laneOffsets.count < count { laneOffsets.append(0) }

        let nextOffset = laneOffsets[lane] + 1
        let nextIndex = currentPage * count + lane + nextOffset * count
        if nextIndex < playbackQueue.count {
            laneOffsets[lane] = nextOffset
        } else if UserDefaults.standard.bool(forKey: PlaybackSettings.wrapAroundKey) {
            // Wrap just this lane back to its page position
            laneOffsets[lane] = 0
        }
        // Otherwise the lane stays on its finished (paused) video.
    }

    func goPrevious() {
        guard canGoPrevious else { return }
        currentPage -= 1
        resetLaneOffsets()
    }

    private func resetLaneOffsets() {
        laneOffsets = Array(repeating: 0, count: max(1, simultaneousCount))
        focusedLane = nil
    }

    func toggleFocus(lane: Int) {
        focusedLane = focusedLane == lane ? nil : lane
    }

    // MARK: - Aspect ratios & dynamic layout

    /// Width/height of the video, loading it in the background on first ask.
    func aspect(for video: VideoItem) -> CGFloat {
        if let ratio = aspectCache[video.url] { return ratio }
        loadAspect(for: video.url)
        return 16.0 / 9.0
    }

    private func loadAspect(for url: URL) {
        guard !aspectLoadsInFlight.contains(url) else { return }
        aspectLoadsInFlight.insert(url)
        Task {
            var ratio: CGFloat? = nil
            if let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
               let size = try? await track.load(.naturalSize),
               size.width > 0, size.height > 0 {
                ratio = size.width / size.height
            }
            aspectCache[url] = ratio ?? 16.0 / 9.0
            aspectLoadsInFlight.remove(url)
        }
    }

    /// Absolute pixel rect for each visible lane, arranged to minimize black space.
    func slotRects(containerSize: CGSize) -> [CGRect] {
        let videos = currentVideos
        guard containerSize.width > 1, containerSize.height > 1, !videos.isEmpty else {
            return Array(repeating: .zero, count: videos.count)
        }
        let aspects = videos.map { $0.map { aspect(for: $0) } ?? CGFloat(16.0 / 9.0) }
        let containerAspect = containerSize.width / containerSize.height
        return DynamicGridArranger.arrange(aspects: aspects, containerAspect: containerAspect, focused: focusedLane)
            .map { CGRect(x: $0.minX * containerSize.width, y: $0.minY * containerSize.height,
                          width: $0.width * containerSize.width, height: $0.height * containerSize.height) }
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
        resetLaneOffsets()
    }

    /// Space bar: bump the number of simultaneous videos, wrapping 4 → 1.
    func cycleSimultaneous() {
        simultaneousCount = simultaneousCount % 4 + 1
    }

    // MARK: - Preview overlay & floating video

    /// Opens the quick preview without changing the current page.
    func openPreview(video: VideoItem) {
        previewVideo = video
    }

    func closePreview() {
        previewVideo = nil
    }

    /// Position of the previewed video in the playback queue.
    var previewIndex: Int? {
        guard let video = previewVideo else { return nil }
        return playbackQueue.firstIndex(where: { $0.id == video.id })
    }

    func canPreviewStep(_ delta: Int) -> Bool {
        guard let index = previewIndex else { return false }
        let next = index + delta
        return playbackQueue.indices.contains(next)
    }

    /// Slide to the neighboring video in the queue (no page navigation).
    func previewStep(_ delta: Int) {
        guard let index = previewIndex else { return }
        let next = index + delta
        guard playbackQueue.indices.contains(next) else { return }
        previewVideo = playbackQueue[next]
    }

    /// Pop the video out into (or close) the floating always-on-top window.
    func toggleFloating(_ video: VideoItem) {
        if isFloating {
            floatingController?.close()
            floatingController = nil
            isFloating = false
            return
        }
        floatingController = FloatingVideoController(
            url: video.url,
            title: video.name
        ) { [weak self] in
            self?.floatingController = nil
            self?.isFloating = false
        }
        isFloating = true
    }

    func isCurrentlyPlaying(_ video: VideoItem) -> Bool {
        currentVideos.contains(where: { $0?.id == video.id })
    }

    // MARK: - Private

    /// On launch, re-opens the last selected folder if it still exists on disk.
    private func restoreLastFolder() {
        guard let path = UserDefaults.standard.string(forKey: Self.lastFolderKey) else { return }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            // Folder no longer available; forget it so we don't retry next launch.
            UserDefaults.standard.removeObject(forKey: Self.lastFolderKey)
            return
        }
        let url = URL(fileURLWithPath: path)
        selectedFolderURL = url
        loadVideos(from: url)
    }

    private func loadVideos(from url: URL) {
        // Walk the folder tree, including subfolders
        let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles],
            errorHandler: { itemURL, error in
                print("Skipped \(itemURL.lastPathComponent): \(error.localizedDescription)")
                return true  // keep walking past unreadable entries
            }
        )

        var found: [URL] = []
        while let item = enumerator?.nextObject() as? URL {
            guard let values = try? item.resourceValues(forKeys: [.isRegularFileKey]),
                  values.isRegularFile == true,
                  Self.videoExtensions.contains(item.pathExtension.lowercased()) else { continue }
            found.append(item)
        }

        allVideos = found.sorted {
            $0.path.localizedStandardCompare($1.path) == .orderedAscending
        }.map { VideoItem(url: $0) }
        buildQueue()
    }

    /// Builds (or rebuilds) the playback queue. In random mode the queue is
    /// shuffled once; navigation never repeats a video within one pass.
    private func buildQueue() {
        playbackQueue = isRandomMode ? allVideos.shuffled() : allVideos
        currentPage = 0
        resetLaneOffsets()
    }
}
