import SwiftUI

struct VideoGridView: View {
    @EnvironmentObject var viewModel: LibraryViewModel

    var body: some View {
        ZStack {
            Color.black

            if viewModel.playbackQueue.isEmpty {
                emptyState
            } else {
                videoGrid
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button(action: viewModel.goPrevious) {
                    Image(systemName: "chevron.backward")
                }
                .disabled(!viewModel.canGoPrevious)
                .help("Previous Page (←)")

                Text(viewModel.progressText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(minWidth: 80, alignment: .center)

                Button(action: { viewModel.goNext() }) {
                    Image(systemName: "chevron.forward")
                }
                .disabled(!viewModel.canGoNext)
                .help("Next Page (→)")
            }

            ToolbarItemGroup(placement: .automatic) {
                Divider()
                Button(action: viewModel.toggleRandomMode) {
                    Label(
                        viewModel.isRandomMode ? "Random: On" : "Random: Off",
                        systemImage: viewModel.isRandomMode ? "shuffle.circle.fill" : "shuffle.circle"
                    )
                }
                .help(viewModel.isRandomMode ? "Switch to sequential" : "Switch to random")
            }
        }
        // Keyboard navigation (←/→, digits, Space) is handled by the global
        // key monitor in ContentView so it works regardless of focus.
    }

    // MARK: - Grid layout

    private var videoGrid: some View {
        GeometryReader { geo in
            let rects = viewModel.slotRects(containerSize: geo.size)
            ZStack {
                ForEach(0..<rects.count, id: \.self) { lane in
                    slotView(lane: lane, rect: rects[lane], videos: viewModel.currentVideos)
                }
            }
        }
        .padding(4)
    }

    @ViewBuilder
    private func slotView(lane: Int, rect: CGRect, videos: [VideoItem?]) -> some View {
        if lane < videos.count {
            Group {
                if let video = videos[lane] {
                    VideoPlayerCell(
                        video: video,
                        hotkey: lane + 1,
                        isFocused: viewModel.focusedLane == lane,
                        onToggleFocus: {
                            withAnimation(.easeInOut(duration: 0.25)) { viewModel.toggleFocus(lane: lane) }
                        },
                        onSkip: {
                            withAnimation(.easeInOut(duration: 0.25)) { viewModel.videoDidFinish(lane: lane) }
                        },
                        onAdvance: {
                            withAnimation(.easeInOut(duration: 0.25)) { viewModel.videoDidFinish(lane: lane) }
                        }
                    )
                    .id(video.id)       // Force rebuild when video changes
                } else {
                    EmptyVideoSlot()
                }
            }
            // Small gutter between slots
            .frame(width: max(rect.width - 4, 10), height: max(rect.height - 4, 10))
            .position(x: rect.midX, y: rect.midY)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 64))
                .foregroundColor(.secondary.opacity(0.35))
            VStack(spacing: 6) {
                Text("No Videos Loaded")
                    .font(.title2)
                    .foregroundColor(.secondary.opacity(0.8))
                Text("Open a folder in the sidebar to get started")
                    .font(.callout)
                    .foregroundColor(.secondary.opacity(0.5))
            }
        }
    }
}

// MARK: - Empty slot placeholder

struct EmptyVideoSlot: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.08))
            Image(systemName: "rectangle.dashed")
                .font(.system(size: 28))
                .foregroundColor(.secondary.opacity(0.25))
        }
    }
}
