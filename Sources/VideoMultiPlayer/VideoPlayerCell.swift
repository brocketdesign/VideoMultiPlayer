import SwiftUI
import AVKit
import AVFoundation

// MARK: - Video Player Cell

struct VideoPlayerCell: View {
    let video: VideoItem
    /// Keyboard shortcut (1-4) shown as a badge; pressing it toggles focus.
    var hotkey: Int = 0
    var isFocused: Bool = false
    var onToggleFocus: () -> Void = {}
    var onSkip: () -> Void = {}
    var isBookmarked: Bool = false
    var onBookmark: () -> Void = {}
    /// Global pause (Shift+Space).
    var isPaused: Bool = false

    @StateObject private var holder = PlayerHolder()
    @State private var isHovering = false
    /// Fades the cell in when a new video loads, smoothing the skip transition.
    @State private var fadeIn = false
    /// nil = follow the global settings value; set = per-video override.
    @State private var controlsOverride: Bool?
    @AppStorage(PlaybackSettings.advanceOnFinishKey) private var advanceOnFinish = true
    @AppStorage(PlaybackSettings.showControlsKey) private var showControls = false
    var onAdvance: () -> Void = {}

    private var controlsEnabled: Bool { controlsOverride ?? showControls }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black

            AVPlayerViewRepresentation(player: holder.player, showControls: controlsEnabled)

            // Slim progress bar: shows what ends soon; click or drag to seek.
            ProgressBar(progress: holder.progress) { holder.seek(toFraction: $0) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .opacity(fadeIn ? 1 : 0)
        .overlay(alignment: .topLeading) {
            // Hotkey badge: press this digit (or click it) to make the video the main one
            if hotkey > 0 {
                Button(action: onToggleFocus) {
                    Text("\(hotkey)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 18, height: 18)
                        .background(
                            Circle().fill(isFocused ? Color.accentColor : Color.black.opacity(0.45))
                        )
                }
                .buttonStyle(.plain)
                .help("Make main video (press \(hotkey))")
                .padding(6)
            }
        }
        .overlay(alignment: .bottomLeading) {
            // Persistent star so bookmarked videos are recognizable at a glance
            if isBookmarked && !isHovering {
                Image(systemName: "star.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.yellow)
                    .shadow(radius: 2)
                    .padding(.leading, 8)
                    .padding(.bottom, 10)
            }
        }
        .overlay {
            if isPaused {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white.opacity(0.85))
                    .shadow(radius: 6)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            // Hover action cluster: bookmark, expand, skip, controls toggle
            if isHovering {
                HStack(spacing: 6) {
                    hoverButton(
                        icon: isBookmarked ? "star.fill" : "star",
                        help: isBookmarked ? "Remove from bookmarks (B)" : "Bookmark this video (B)",
                        tint: isBookmarked ? .yellow : nil
                    ) { onBookmark() }

                    hoverButton(
                        icon: isFocused
                            ? "arrow.down.backward.and.arrow.up.forward"
                            : "arrow.up.backward.and.arrow.down.forward",
                        help: isFocused ? "Restore size" : "Expand this video"
                    ) { onToggleFocus() }

                    hoverButton(icon: "forward.end.fill", help: "Skip to next video") { onSkip() }

                    hoverButton(
                        icon: "slider.horizontal.3",
                        help: controlsEnabled ? "Hide video controls" : "Show video controls",
                        active: controlsEnabled
                    ) {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if controlsOverride == nil { controlsOverride = !showControls }
                            else { controlsOverride = nil }
                        }
                    }
                }
                .padding(6)
                .transition(.opacity)
            }
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onChange(of: isPaused) { _, paused in
            if paused { holder.player.pause() } else { holder.player.play() }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.3)) { fadeIn = true }
            holder.play(url: video.url, positionKey: video.id) { [advanceOnFinish, onAdvance] in
            if advanceOnFinish {
                onAdvance()
            } else {
                holder.seekToStartAndPlay()
            }
        }
            if isPaused { holder.player.pause() }
        }
        .onDisappear {
            holder.stop()
        }
    }

    private func hoverButton(icon: String, help: String, active: Bool = false,
                             tint: Color? = nil,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(tint ?? (active ? .accentColor : .white))
                .frame(width: 24, height: 24)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Slim progress bar

struct ProgressBar: View {
    let progress: Double
    /// Called with a 0...1 fraction when the user clicks or drags the bar.
    var onSeek: ((Double) -> Void)? = nil

    @State private var isHovering = false
    @State private var dragFraction: Double? = nil

    var body: some View {
        GeometryReader { geo in
            let shown = min(max(dragFraction ?? progress, 0), 1)
            let active = isHovering || dragFraction != nil
            ZStack(alignment: .bottomLeading) {
                // Taller transparent hit area so the slim bar is easy to grab.
                Color.clear.contentShape(Rectangle())
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.18))
                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * shown)
                }
                .frame(height: active && onSeek != nil ? 7 : 3)
                if active && onSeek != nil {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 13, height: 13)
                        .offset(x: geo.size.width * shown - 6.5, y: 3)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard onSeek != nil, geo.size.width > 0 else { return }
                        let f = min(max(value.location.x / geo.size.width, 0), 1)
                        dragFraction = f
                        onSeek?(f)
                    }
                    .onEnded { _ in dragFraction = nil },
                including: onSeek == nil ? .none : .all
            )
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: active)
        }
        .frame(height: onSeek == nil ? 3 : 16)
    }
}

// MARK: - Playback positions

/// Remembers where each video was, so a cell rebuilt for the same video
/// (e.g. after changing the number of videos) resumes instead of restarting.
@MainActor
enum PlaybackPositions {
    static var seconds: [UUID: Double] = [:]
}

// MARK: - Player Holder

/// Owns the AVPlayer for a single video cell.
/// Lives as a @StateObject so it survives SwiftUI re-renders of the same cell.
final class PlayerHolder: ObservableObject {
    let player: AVPlayer
    @Published private(set) var progress: Double = 0
    private var loopObserver: Any?
    private var timeObserver: Any?

    init() {
        player = AVPlayer()
        player.automaticallyWaitsToMinimizeStalling = true
    }

    private var positionKey: UUID?

    func play(url: URL, positionKey: UUID? = nil, onEnd: @escaping () -> Void) {
        self.positionKey = positionKey
        // Remove previous observers
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }

        let item = AVPlayerItem(url: url)

        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.progress = 1
            if let key = self?.positionKey {
                MainActor.assumeIsolated { PlaybackPositions.seconds[key] = nil }
            }
            // In advance mode the ended cell pauses; the page navigation brings up new videos.
            self?.player.pause()
            onEnd()
        }

        // Update the progress bar ~4x per second
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self, let duration = self.player.currentItem?.duration.seconds,
                  duration.isFinite, duration > 0 else { return }
            self.progress = time.seconds / duration
            if let key = self.positionKey, time.seconds > 0.5, self.progress < 0.98 {
                MainActor.assumeIsolated { PlaybackPositions.seconds[key] = time.seconds }
            }
        }

        player.replaceCurrentItem(with: item)
        if let key = positionKey,
           let resume = MainActor.assumeIsolated({ PlaybackPositions.seconds[key] }) {
            player.seek(to: CMTime(seconds: resume, preferredTimescale: 600),
                        toleranceBefore: .zero, toleranceAfter: .zero)
        }
        player.play()
    }

    /// Jump to a 0...1 position of the current item (progress bar scrubbing).
    func seek(toFraction fraction: Double) {
        guard let duration = player.currentItem?.duration.seconds,
              duration.isFinite, duration > 0 else { return }
        let f = min(max(fraction, 0), 1)
        progress = f
        player.seek(to: CMTime(seconds: duration * f, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Used by the loop mode to restart the finished item.
    func seekToStartAndPlay() {
        player.seek(to: .zero)
        player.play()
    }

    func stop() {
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }
        if let obs = timeObserver {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        progress = 0
        player.pause()
        player.replaceCurrentItem(with: nil)
    }

    deinit {
        stop()
    }
}

// MARK: - AVPlayerView wrapper

struct AVPlayerViewRepresentation: NSViewRepresentable {
    let player: AVPlayer
    var showControls: Bool

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.showsTimecodes = false
        view.allowsMagnification = false
        view.wantsLayer = true
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        nsView.player = player
        nsView.controlsStyle = showControls ? .inline : .none
    }
}
