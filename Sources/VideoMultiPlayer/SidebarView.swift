import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var viewModel: LibraryViewModel
    @EnvironmentObject var serverModel: ServerViewModel
    @State private var showsQR = false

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

            // Bookmarked-only playback
            Toggle(isOn: $viewModel.showBookmarkedOnly) {
                Label("Bookmarked only (\(viewModel.bookmarkedCount))",
                      systemImage: viewModel.showBookmarkedOnly ? "star.fill" : "star")
                    .font(.callout)
            }
            .toggleStyle(.switch)
            .help("Press B on a hovered video to bookmark it")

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

            Divider()

            mobileAccessSection
        }
        .padding(14)
    }

    // MARK: - QR code views

    /// QR on a white card — the extra margin helps phone cameras lock on.
    private func qrView(_ qr: NSImage) -> some View {
        Image(nsImage: qr)
            .interpolation(.medium)
            .resizable()
            .scaledToFit()
            .padding(8)
            .frame(width: 148, height: 148)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.black.opacity(0.1), lineWidth: 1)
            )
    }

    // MARK: - Mobile Access (local server)

    private var mobileAccessSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle(isOn: $serverModel.isEnabled) {
                    Label("Mobile Access", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.callout)
                }
                .toggleStyle(.switch)

                Spacer(minLength: 0)

                if serverModel.isRunning {
                    Button {
                        showsQR = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .buttonStyle(.bordered)
                    .help("Show QR code")
                }
            }

            if let error = serverModel.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            } else if let urlText = serverModel.urlText {
                HStack(spacing: 6) {
                    Text(urlText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .textSelection(.enabled)
                    Button(action: serverModel.copyURLToPasteboard) {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.bordered)
                    .help("Copy link")
                }

                // Always-visible QR while the server runs: scan and connect.
                if let qr = serverModel.qrImage {
                    VStack(spacing: 6) {
                        qrView(qr)
                        Text("Scan to connect")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                }

                if serverModel.activeConnections > 0 {
                    Label(serverModel.activeConnections == 1
                          ? "1 device connected"
                          : "\(serverModel.activeConnections) devices connected",
                          systemImage: "dot.radiowaves.left.and.right")
                        .font(.caption2)
                        .foregroundColor(.green)
                }

                if viewModel.playbackQueue.isEmpty {
                    Label("Open a folder to share its videos", systemImage: "info.circle")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .popover(isPresented: $showsQR) {
            VStack(spacing: 12) {
                Text("Scan to watch on your phone")
                    .font(.headline)
                if let qr = serverModel.qrImage {
                    qrView(qr)
                        .frame(width: 200, height: 200)
                }
                Text(serverModel.urlText ?? "")
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                Text("Your phone must be on the same Wi-Fi network as this Mac.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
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
