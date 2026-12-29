import SwiftUI
import AppKit
import AVKit

// MARK: - Preview Overlay

/// Opens over the whole window when a video is clicked in the sidebar.
/// Shows a large player with prev/next controls so you can slide through
/// the queue without leaving the current page. Can also pop the video out
/// into a floating always-on-top window.
struct PreviewOverlay: View {
    @EnvironmentObject var viewModel: LibraryViewModel
    @StateObject private var holder = PlayerHolder()
    @AppStorage(PlaybackSettings.showControlsKey) private var showControls = false

    var body: some View {
        ZStack {
            // Click outside to dismiss
            Color.black.opacity(0.65)
                .onTapGesture { viewModel.closePreview() }

            if let video = viewModel.previewVideo {
                VStack(spacing: 14) {
                    header(video)
                    playerCard(video)
                    navigationRow(video)
                }
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.background)
                        .shadow(color: .black.opacity(0.5), radius: 24)
                )
                .padding(44)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .onAppear {
            if let video = viewModel.previewVideo {
                holder.play(url: video.url) { holder.seekToStartAndPlay() } // loop in preview
            }
        }
        .onChange(of: viewModel.previewVideo?.id) { _ in
            if let video = viewModel.previewVideo {
                holder.play(url: video.url) { holder.seekToStartAndPlay() }
            }
        }
        .onExitCommand { viewModel.closePreview() }  // Esc closes
    }

    // MARK: Header

    private func header(_ video: VideoItem) -> some View {
        HStack(spacing: 10) {
            Label(video.name, systemImage: "film")
                .font(.headline)
                .lineLimit(1)

            Spacer()

            if viewModel.isFloating {
                Label("Floating", systemImage: "pip.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Button {
                viewModel.toggleFloating(video)
            } label: {
                Image(systemName: viewModel.isFloating ? "pip.exit" : "pip.enter")
            }
            .buttonStyle(.bordered)
            .help(viewModel.isFloating ? "Close floating video" : "Show as floating video")

            Button {
                viewModel.closePreview()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .help("Close preview (Esc)")
        }
    }

    // MARK: Player card

    @ViewBuilder
    private func playerCard(_ video: VideoItem) -> some View {
        let aspect = min(max(viewModel.aspect(for: video), 0.4), 3.0)
        ZStack(alignment: .bottom) {
            AVPlayerViewRepresentation(player: holder.player, showControls: showControls)
            ProgressBar(progress: holder.progress) { holder.seek(toFraction: $0) }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .frame(maxWidth: 960, maxHeight: 560)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: Slider navigation

    private func navigationRow(_ video: VideoItem) -> some View {
        HStack {
            Button {
                viewModel.previewStep(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(!viewModel.canPreviewStep(-1))
            .help("Previous video")

            Spacer()

            if let index = viewModel.previewIndex {
                Text("\(index + 1) of \(viewModel.playbackQueue.count)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                viewModel.previewStep(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!viewModel.canPreviewStep(1))
            .help("Next video")
        }
    }
}

// MARK: - Floating Video Window

/// A small always-on-top panel playing a video independently of the grid.
@MainActor
final class FloatingVideoController: NSObject, NSWindowDelegate {
    private let player = AVPlayer()
    private let panel: NSPanel
    private let onClose: () -> Void

    init(url: URL, title: String, onClose: @escaping () -> Void) {
        self.onClose = onClose

        let content = AVPlayerView()
        content.player = player
        content.controlsStyle = .inline

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 270),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = title
        panel.contentView = content
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 240, height: 150)
        panel.delegate = nil  // set after super.init

        super.init()

        panel.delegate = self
        panel.center()
        if let screen = panel.screen ?? NSScreen.main {
            let topRight = NSPoint(
                x: screen.visibleFrame.maxX - panel.frame.width - 20,
                y: screen.visibleFrame.maxY - 20
            )
            panel.setFrameTopLeftPoint(topRight)
        }

        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()
        panel.orderFrontRegardless()
    }

    func close() {
        panel.close()  // triggers windowWillClose → cleanup
    }

    func windowWillClose(_ notification: Notification) {
        player.pause()
        onClose()
    }
}
