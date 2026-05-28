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

                Button(action: viewModel.goNext) {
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
        // Keyboard navigation
        .onKeyPress(.leftArrow)  { viewModel.goPrevious(); return .handled }
        .onKeyPress(.rightArrow) { viewModel.goNext();     return .handled }
    }

    // MARK: - Grid layout

    private var videoGrid: some View {
        GeometryReader { geo in
            let count   = viewModel.simultaneousCount
            let videos  = viewModel.currentVideos
            let cols    = count == 1 ? 1 : 2
            let rows    = count <= 2 ? 1 : 2
            let gap: CGFloat = 4
            let cellW = (geo.size.width  - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let cellH = (geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)

            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<cols, id: \.self) { col in
                            let index = row * cols + col
                            cellView(index: index, videos: videos)
                                .frame(width: cellW, height: cellH)
                        }
                    }
                }
            }
        }
        .padding(4)
    }

    @ViewBuilder
    private func cellView(index: Int, videos: [VideoItem]) -> some View {
        if index < videos.count {
            VideoPlayerCell(video: videos[index])
                .id(videos[index].id)       // Force rebuild when video changes
        } else {
            EmptyVideoSlot()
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
