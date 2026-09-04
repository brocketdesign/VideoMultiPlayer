import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var viewModel: LibraryViewModel

    var body: some View {
        VStack(spacing: 0) {
            controlsSection
            Divider()
            videoListSection
        }
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: 12) {

            // App title
            HStack(spacing: 6) {
                Image(systemName: "play.rectangle.on.rectangle.fill")
                    .foregroundColor(.accentColor)
                    .font(.title3)
                Text("Video Multi-Player")
                    .font(.headline)
            }

            // Folder picker
            VStack(alignment: .leading, spacing: 4) {
                Button(action: viewModel.selectFolder) {
                    Label("Open Folder…", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)

                if let url = viewModel.selectedFolderURL {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.fill")
                            .foregroundColor(.accentColor)
                            .font(.caption)
                        Text(url.lastPathComponent)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(viewModel.allVideos.count)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text("videos")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Divider()

            // Simultaneous video count
            VStack(alignment: .leading, spacing: 5) {
                Text("Simultaneous Videos")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Picker("", selection: $viewModel.simultaneousCount) {
                    ForEach(1...4, id: \.self) { n in
                        Text("\(n)").tag(n)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            // Random mode
            HStack {
                Toggle(isOn: Binding(
                    get: { viewModel.isRandomMode },
                    set: { _ in viewModel.toggleRandomMode() }
                )) {
                    Label(
                        viewModel.isRandomMode ? "Random Mode" : "Sequential",
                        systemImage: viewModel.isRandomMode ? "shuffle.circle.fill" : "list.number"
                    )
                    .font(.callout)
                }
                .toggleStyle(.switch)

                if viewModel.isRandomMode {
                    Button(action: viewModel.reshuffle) {
                        Image(systemName: "arrow.2.squarepath")
                    }
                    .buttonStyle(.bordered)
                    .help("Reshuffle queue")
                }
            }

            Divider()

            // Navigation
            HStack(spacing: 6) {
                Button(action: viewModel.goPrevious) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                        Text("Prev")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!viewModel.canGoPrevious)

                Spacer()

                VStack(spacing: 2) {
                    Text(viewModel.progressText)
                        .font(.caption)
                        .fontWeight(.medium)
                    Text(viewModel.videoRangeText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .multilineTextAlignment(.center)

                Spacer()

                Button(action: { viewModel.goNext() }) {
                    HStack(spacing: 3) {
                        Text("Next")
                        Image(systemName: "chevron.right")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!viewModel.canGoNext)
            }
        }
        .padding(14)
    }

    // MARK: - Video List

    @ViewBuilder
    private var videoListSection: some View {
        if viewModel.playbackQueue.isEmpty {
            emptyLibraryState
        } else {
            List(Array(viewModel.playbackQueue.enumerated()), id: \.element.id) { index, video in
                VideoListRow(video: video, queueIndex: index + 1)
                    .onTapGesture { viewModel.openPreview(video: video) }
                    .listRowBackground(
                        viewModel.isCurrentlyPlaying(video)
                            ? Color.accentColor.opacity(0.14)
                            : Color.clear
                    )
            }
            .listStyle(.sidebar)
        }
    }

    private var emptyLibraryState: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "film.stack")
                .font(.system(size: 40))
                .foregroundColor(.secondary.opacity(0.4))
            Text("No Videos")
                .font(.callout)
                .foregroundColor(.secondary)
            Text("Open a folder to load your library")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}

// MARK: - Video List Row

struct VideoListRow: View {
    @EnvironmentObject var viewModel: LibraryViewModel
    let video: VideoItem
    let queueIndex: Int

    var isPlaying: Bool { viewModel.isCurrentlyPlaying(video) }

    var body: some View {
        HStack(spacing: 8) {
            // Badge: queue position or play indicator
            ZStack {
                RoundedRectangle(cornerRadius: 5)
                    .fill(isPlaying ? Color.accentColor : Color.secondary.opacity(0.15))
                    .frame(width: 28, height: 28)
                if isPlaying {
                    Image(systemName: "play.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.white)
                } else {
                    Text("\(queueIndex)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }

            // Name + extension
            VStack(alignment: .leading, spacing: 2) {
                Text(video.name)
                    .font(.system(size: 12, weight: isPlaying ? .semibold : .regular))
                    .lineLimit(2)
                Text(video.fileExtension)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 0)

            // Playing pulse dot
            if isPlaying {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}
