import Foundation
import AppKit
import AVFoundation
import Combine

@MainActor
class LibraryViewModel: ObservableObject {

    // MARK: - Published State

    @Published var allVideos: [VideoItem] = []
    @Published var selectedFolderURL: URL?
    @Published var isRandomMode: Bool = false {
        didSet {
            guard oldValue != isRandomMode else { return }
            UserDefaults.standard.set(isRandomMode, forKey: Self.randomModeKey)
        }
    }
    @Published private(set) var playbackQueue: [VideoItem] = []
    /// Queue index shown in each grid cell (lane); nil = empty cell.
    @Published private(set) var laneIndices: [Int?] = [] {
        didSet { saveSession() }
    }
    /// First queue index never shown yet. Every new video comes from here, so
    /// a pass through the (shuffled) queue never repeats a video.
    private(set) var nextIndex: Int = 0
    /// Lane currently expanded via its focus button; nil = no focus.
    @Published var focusedLane: Int? = nil
    /// Video shown in the preview overlay (sidebar click); nil = closed.
    @Published var previewVideo: VideoItem?
    /// True while a floating always-on-top video window is open.
    @Published private(set) var isFloating: Bool = false
    private var floatingController: FloatingVideoController?
    /// EXPERIMENTAL: mirrors the first visible video as a live desktop
    /// wallpaper that follows the user across all Spaces. Off by default.
    @Published var isWallpaperEnabled: Bool =
        UserDefaults.standard.bool(forKey: PlaybackSettings.videoWallpaperKey) {
        didSet {
            guard oldValue != isWallpaperEnabled else { return }
            UserDefaults.standard.set(isWallpaperEnabled, forKey: PlaybackSettings.videoWallpaperKey)
            syncWallpaper()
        }
    }
    private var wallpaperController: VideoWallpaperController?
    private var wallpaperCancellables: Set<AnyCancellable> = []
    /// Cached width/height ratio per video URL, loaded asynchronously.
    @Published private(set) var aspectCache: [URL: CGFloat] = [:]
    private var aspectLoadsInFlight: Set<URL> = []
    /// Last known aspect per lane. While a newly swapped-in video's real ratio
    /// is still loading, its lane keeps the previous aspect so the grid doesn't
    /// transiently rearrange (and then rearrange again once the ratio loads).
    private var stableLaneAspects: [CGFloat] = []
    /// Shift+Space: pauses/resumes every visible video.
    @Published var isPaused: Bool = false
    /// Last laid-out grid, in window (SwiftUI global, top-left origin) coords.
    /// Used to find the video under the pointer at the moment a key is pressed,
    /// since hover events go stale when the layout changes under a still mouse.
    var gridFrameInWindow: CGRect = .zero
    var laneRectsInGrid: [CGRect] = []
    /// Show only videos stored in the bookmarks folder.
    @Published var showBookmarkedOnly: Bool =
        UserDefaults.standard.bool(forKey: LibraryViewModel.bookmarkedOnlyKey) {
        didSet {
            guard oldValue != showBookmarkedOnly else { return }
            UserDefaults.standard.set(showBookmarkedOnly, forKey: Self.bookmarkedOnlyKey)
            buildQueue()
        }
    }
    /// Transient message shown after a bookmark action.
    @Published var toastMessage: String?
    private var toastTask: Task<Void, Never>?
    static let bookmarkFolderName = "Bookmarked"
    private static let bookmarkedOnlyKey = "sessionBookmarkedOnly"
    /// bookmarked path → original path, so un-bookmarking puts the file back.
    private static let bookmarkOriginsKey = "bookmarkOriginalPaths"
    private static let lastFolderKey = "lastSelectedFolderPath"
    private static let simultaneousCountKey = "sessionSimultaneousCount"
    private static let randomModeKey = "sessionRandomMode"
    private static let laneIndicesKey = "sessionLaneIndices"
    private static let nextIndexKey = "sessionNextIndex"
    private static let queueOrderKey = "sessionQueueOrder"
    private var isRestoring = false

    init() {
        let defaults = UserDefaults.standard
        let savedCount = defaults.integer(forKey: Self.simultaneousCountKey)
        if (1...4).contains(savedCount) {
            simultaneousCount = savedCount
        }
        isRandomMode = defaults.bool(forKey: Self.randomModeKey)
        isRestoring = true
        restoreLastFolder()
        isRestoring = false
        observeWallpaperVideo()
        syncWallpaper()
    }

    /// Changing simultaneousCount keeps every video already on screen (and
    /// where it was in its playback); added cells take videos never shown yet.
    @Published var simultaneousCount: Int = 2 {
        didSet {
            guard oldValue != simultaneousCount else { return }
            UserDefaults.standard.set(simultaneousCount, forKey: Self.simultaneousCountKey)
            guard !playbackQueue.isEmpty else { return }
            var shown = laneIndices.compactMap { $0 }
            var focusedIndex: Int? = nil
            if let lane = focusedLane, lane < laneIndices.count, let idx = laneIndices[lane] {
                focusedIndex = idx
                // The focused video survives a shrink: move it to the front.
                shown.removeAll { $0 == idx }
                shown.insert(idx, at: 0)
            }
            shown = Array(shown.prefix(simultaneousCount))
            var lanes: [Int?] = shown
            while lanes.count < simultaneousCount { lanes.append(takeNextIndex(excluding: lanes)) }
            laneIndices = lanes
            focusedLane = focusedIndex.flatMap { idx in lanes.firstIndex(of: idx) }
        }
    }

    /// Page-like position derived from how far through the queue we are.
    var currentPage: Int {
        let count = max(1, simultaneousCount)
        return max(0, nextIndex - 1) / count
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
        guard !playbackQueue.isEmpty else { return [] }
        return laneIndices.map { idx in
            idx.flatMap { playbackQueue.indices.contains($0) ? playbackQueue[$0] : nil }
        }
    }

    var totalPages: Int {
        guard simultaneousCount > 0, !playbackQueue.isEmpty else { return 1 }
        return (playbackQueue.count + simultaneousCount - 1) / simultaneousCount
    }

    var canGoNext: Bool { nextIndex < playbackQueue.count }
    var canGoPrevious: Bool { (laneIndices.compactMap { $0 }.min() ?? 0) > 0 }

    var progressText: String {
        guard !playbackQueue.isEmpty else { return "—" }
        return "Page \(currentPage + 1) of \(totalPages)"
    }

    var videoRangeText: String {
        guard !playbackQueue.isEmpty else { return "" }
        return "\(nextIndex) of \(playbackQueue.count) videos seen"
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
            fillLanes(from: nextIndex)
        } else if wrap && UserDefaults.standard.bool(forKey: PlaybackSettings.wrapAroundKey) == true {
            fillLanes(from: 0)
        }
    }

    /// Called when one video reaches its end (or is skipped): only that cell
    /// moves on, to the next never-shown video; the other cells keep playing.
    func videoDidFinish(lane: Int) {
        guard lane >= 0, lane < laneIndices.count, !playbackQueue.isEmpty else { return }
        let others = laneIndices.enumerated().filter { $0.offset != lane }.map(\.element)
        if nextIndex >= playbackQueue.count {
            guard UserDefaults.standard.bool(forKey: PlaybackSettings.wrapAroundKey) else { return }
            nextIndex = 0  // whole queue seen: start a new pass
        }
        if let idx = takeNextIndex(excluding: others) {
            laneIndices[lane] = idx
        }
        // Otherwise the lane stays on its finished (paused) video.
    }

    /// N key: swaps every cell except the highlighted (focused) one for
    /// never-shown videos; with nothing highlighted, swaps them all.
    func refreshUnfocused() {
        let before = laneIndices
        for lane in laneIndices.indices where lane != focusedLane {
            videoDidFinish(lane: lane)
        }
        let changed = zip(before, laneIndices).filter { $0 != $1 }.count
        if changed == 0 {
            showToast("No unseen videos left")
        } else if let lane = focusedLane {
            showToast("New videos — kept video \(lane + 1)")
        } else {
            showToast("New videos")
        }
    }

    func goPrevious() {
        guard canGoPrevious else { return }
        let first = laneIndices.compactMap { $0 }.min() ?? 0
        fillLanes(from: max(0, first - max(1, simultaneousCount)))
    }

    /// Shows `count` consecutive queue videos starting at `start`.
    private func fillLanes(from start: Int) {
        let count = max(1, simultaneousCount)
        let end = min(start + count, playbackQueue.count)
        laneIndices = (0..<count).map { start + $0 < end ? start + $0 : nil }
        nextIndex = max(end, 0)
        saveSession()
        focusedLane = nil
    }

    /// Hands out the next never-shown queue index, skipping any already on screen.
    private func takeNextIndex(excluding visible: [Int?]) -> Int? {
        while nextIndex < playbackQueue.count {
            let idx = nextIndex
            nextIndex += 1
            if !visible.contains(idx) { saveSession(); return idx }
        }
        return nil
    }

    func toggleFocus(lane: Int) {
        focusedLane = focusedLane == lane ? nil : lane
    }

    // MARK: - Pause & bookmarks

    func togglePause() { isPaused.toggle() }

    /// Lane the keyboard shortcut targets: the one under the pointer,
    /// else the expanded one, else the only one.
    func highlightedLane(pointer: CGPoint?) -> Int? {
        let videos = currentVideos
        if let pointer, gridFrameInWindow.contains(pointer) {
            let local = CGPoint(x: pointer.x - gridFrameInWindow.minX, y: pointer.y - gridFrameInWindow.minY)
            if let lane = laneRectsInGrid.firstIndex(where: { $0.contains(local) }),
               lane < videos.count, videos[lane] != nil { return lane }
        }
        if let lane = focusedLane, lane < videos.count, videos[lane] != nil { return lane }
        if videos.count == 1, videos[0] != nil { return 0 }
        return nil
    }

    var bookmarksFolderURL: URL? {
        selectedFolderURL?.appendingPathComponent(Self.bookmarkFolderName, isDirectory: true)
    }

    var bookmarkedCount: Int { allVideos.filter(isBookmarked).count }

    func isBookmarked(_ video: VideoItem) -> Bool {
        guard let folder = bookmarksFolderURL?.standardizedFileURL.path else { return false }
        return video.url.standardizedFileURL.path.hasPrefix(folder + "/")
    }

    /// B key: bookmark / un-bookmark the highlighted video.
    func toggleBookmarkHighlighted(pointer: CGPoint?) {
        guard let lane = highlightedLane(pointer: pointer), let video = currentVideos[lane] else {
            showToast("Hover a video to bookmark it")
            return
        }
        toggleBookmark(video)
    }

    /// Moves the file into `<library>/Bookmarked/`, or back to where it came from.
    func toggleBookmark(_ video: VideoItem) {
        guard let folder = bookmarksFolderURL else { return }
        let fm = FileManager.default
        var origins = UserDefaults.standard.dictionary(forKey: Self.bookmarkOriginsKey) as? [String: String] ?? [:]
        let wasBookmarked = isBookmarked(video)
        let destination: URL
        if wasBookmarked {
            let original = origins[video.url.path].map { URL(fileURLWithPath: $0) }
                ?? selectedFolderURL!.appendingPathComponent(video.url.lastPathComponent)
            destination = uniqueURL(original)
        } else {
            destination = uniqueURL(folder.appendingPathComponent(video.url.lastPathComponent))
        }
        do {
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: video.url, to: destination)
        } catch {
            showToast("Couldn't move file: \(error.localizedDescription)")
            return
        }
        if wasBookmarked {
            origins.removeValue(forKey: video.url.path)
        } else {
            origins[destination.path] = video.url.path
        }
        UserDefaults.standard.set(origins, forKey: Self.bookmarkOriginsKey)

        // Same id keeps the playing cell alive (the open file follows the move).
        let moved = VideoItem(url: destination, id: video.id)
        allVideos = allVideos.map { $0.id == video.id ? moved : $0 }
        if previewVideo?.id == video.id { previewVideo = moved }
        if showBookmarkedOnly && wasBookmarked {
            // It no longer belongs in the bookmarked-only queue.
            if let removed = playbackQueue.firstIndex(where: { $0.id == video.id }) {
                playbackQueue.remove(at: removed)
                if removed < nextIndex { nextIndex -= 1 }
                var lanes = laneIndices.map { idx -> Int? in
                    guard let idx else { return nil }
                    if idx == removed { return nil }
                    return idx > removed ? idx - 1 : idx
                }
                for lane in lanes.indices where lanes[lane] == nil && laneIndices[lane] == removed {
                    lanes[lane] = takeNextIndex(excluding: lanes)
                }
                laneIndices = lanes
            }
        } else {
            playbackQueue = playbackQueue.map { $0.id == video.id ? moved : $0 }
        }
        showToast(wasBookmarked ? "Removed from bookmarks" : "Bookmarked ★ \(video.name)")
    }

    private func uniqueURL(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        let dir = url.deletingLastPathComponent()
        var n = 2
        while true {
            let candidate = dir.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            n += 1
        }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            toastMessage = nil
        }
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
        let aspects = videos.enumerated().map { lane, video -> CGFloat in
            guard let video else {
                return lane < stableLaneAspects.count ? stableLaneAspects[lane] : CGFloat(16.0 / 9.0)
            }
            if let cached = aspectCache[video.url] {
                if lane < stableLaneAspects.count { stableLaneAspects[lane] = cached }
                return cached
            }
            loadAspect(for: video.url)
            // Real ratio still loading: hold the lane's previous layout stable.
            return lane < stableLaneAspects.count ? stableLaneAspects[lane] : CGFloat(16.0 / 9.0)
        }
        while stableLaneAspects.count < aspects.count { stableLaneAspects.append(16.0 / 9.0) }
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
        fillLanes(from: index)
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

    // MARK: - Experimental desktop wallpaper

    /// Replays the wallpaper whenever the first visible video changes.
    private func observeWallpaperVideo() {
        // @Published fires on willSet, so defer to the next main-queue pass
        // to read `currentVideos` after the state has settled.
        Publishers.Merge4(
            $playbackQueue.map { _ in () },
            $laneIndices.map { _ in () },
            $focusedLane.map { _ in () },
            $simultaneousCount.map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .map { [weak self] _ in self?.currentVideos.first ?? nil }
        .removeDuplicates()
        .sink { [weak self] video in
            guard let self, self.isWallpaperEnabled else { return }
            self.syncWallpaper(to: video)
        }
        .store(in: &wallpaperCancellables)
    }

    private func syncWallpaper() {
        syncWallpaper(to: currentVideos.first ?? nil)
    }

    private func syncWallpaper(to video: VideoItem?) {
        guard isWallpaperEnabled, let video else {
            wallpaperController?.hide()
            wallpaperController = nil
            return
        }
        if wallpaperController == nil {
            wallpaperController = VideoWallpaperController()
        }
        wallpaperController?.show(url: video.url)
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
        let source = showBookmarkedOnly ? allVideos.filter(isBookmarked) : allVideos
        let defaults = UserDefaults.standard
        if isRestoring, restoreSession(source: source) { return }
        playbackQueue = isRandomMode ? source.shuffled() : source
        defaults.set(playbackQueue.map(\.url.path), forKey: Self.queueOrderKey)
        fillLanes(from: 0)
    }

    /// On launch: reuse the saved (shuffled) order and position so a new
    /// launch continues the same pass instead of reshuffling into repeats.
    private func restoreSession(source: [VideoItem]) -> Bool {
        let defaults = UserDefaults.standard
        guard let order = defaults.stringArray(forKey: Self.queueOrderKey),
              let saved = defaults.array(forKey: Self.laneIndicesKey) as? [Int] else { return false }
        let byPath = Dictionary(source.map { ($0.url.path, $0) }, uniquingKeysWith: { a, _ in a })
        guard order.count == source.count, Set(order) == Set(byPath.keys) else { return false }
        playbackQueue = order.compactMap { byPath[$0] }
        let count = max(1, simultaneousCount)
        var lanes: [Int?] = saved.prefix(count).map { playbackQueue.indices.contains($0) ? $0 : nil }
        nextIndex = min(max(defaults.integer(forKey: Self.nextIndexKey), 0), playbackQueue.count)
        while lanes.count < count { lanes.append(takeNextIndex(excluding: lanes)) }
        laneIndices = lanes
        return true
    }

    private func saveSession() {
        let defaults = UserDefaults.standard
        defaults.set(laneIndices.map { $0 ?? -1 }, forKey: Self.laneIndicesKey)
        defaults.set(nextIndex, forKey: Self.nextIndexKey)
    }
}
