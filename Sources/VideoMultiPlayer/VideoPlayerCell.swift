import SwiftUI
import AVKit
import AVFoundation

// MARK: - Video Player Cell

struct VideoPlayerCell: View {
    let video: VideoItem

    @StateObject private var holder = PlayerHolder()
    @State private var isHovering = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black

            AVPlayerViewRepresentation(player: holder.player)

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
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
        .onAppear  { holder.play(url: video.url) }
        .onDisappear { holder.stop() }
    }
}

// MARK: - Player Holder

/// Owns the AVPlayer for a single video cell.
/// Lives as a @StateObject so it survives SwiftUI re-renders of the same cell.
final class PlayerHolder: ObservableObject {
    let player: AVPlayer
    private var loopObserver: Any?

    init() {
        player = AVPlayer()
        player.automaticallyWaitsToMinimizeStalling = true
    }

    func play(url: URL) {
        // Remove previous end-of-video observer
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }

        let item = AVPlayerItem(url: url)

        // Loop the video when it reaches the end
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.player.seek(to: .zero)
            self?.player.play()
        }

        player.replaceCurrentItem(with: item)
        player.play()
    }

    func stop() {
        if let obs = loopObserver {
            NotificationCenter.default.removeObserver(obs)
            loopObserver = nil
        }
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

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .inline
        view.showsTimecodes = false
        view.allowsMagnification = false
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        nsView.player = player
    }
}
