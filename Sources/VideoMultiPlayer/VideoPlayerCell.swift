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

    @StateObject private var holder = PlayerHolder()
    @State private var isHovering = false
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

            // Slim progress bar so viewers can see which video ends soon
            ProgressBar(progress: holder.progress)

            // Title bar shown on hover
            if isHovering {
                HStack(spacing: 6) {
                    Image(systemName: "film")
                        .font(.caption2)
                    Text(video.name)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer()
                    Text(video.fileExtension)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial)
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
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
        .overlay(alignment: .topTrailing) {
            // Hover action cluster: expand, skip, controls toggle
            if isHovering {
                HStack(spacing: 6) {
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
        .onAppear  { holder.play(url: video.url) { [advanceOnFinish, onAdvance] in
            if advanceOnFinish {
                onAdvance()
            } else {
                holder.seekToStartAndPlay()
            }
        } }
        .onDisappear { holder.stop() }
    }

    private func hoverButton(icon: String, help: String, active: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active ? .accentColor : .white)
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

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.white.opacity(0.18))
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 3)
    }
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

    func play(url: URL, onEnd: @escaping () -> Void) {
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
        }

        player.replaceCurrentItem(with: item)
        player.play()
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
