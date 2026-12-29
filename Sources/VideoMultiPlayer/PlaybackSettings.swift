import SwiftUI

// MARK: - Playback Settings

/// Keys and default values for user-facing playback settings,
/// persisted via UserDefaults (@AppStorage).
enum PlaybackSettings {
    static let advanceOnFinishKey = "advanceOnFinish"
    static let wrapAroundKey = "wrapAroundPages"
    static let showControlsKey = "showVideoControls"
    static let videoWallpaperKey = "experimentalVideoWallpaper"

    /// When true, a finished video advances to the next page instead of looping.
    static let defaultAdvanceOnFinish = true
    /// When true, advancing past the last page wraps back to the first page.
    static let defaultWrapAround = false
    /// Controls are hidden by default (videos start dark and controls auto-hide anyway).
    static let defaultShowControls = false
}

// MARK: - Settings Scene

struct PlaybackSettingsView: View {
    @EnvironmentObject var viewModel: LibraryViewModel
    @AppStorage(PlaybackSettings.advanceOnFinishKey) private var advanceOnFinish = PlaybackSettings.defaultAdvanceOnFinish
    @AppStorage(PlaybackSettings.wrapAroundKey) private var wrapAround = PlaybackSettings.defaultWrapAround
    @AppStorage(PlaybackSettings.showControlsKey) private var showControls = PlaybackSettings.defaultShowControls

    var body: some View {
        Form {
            Picker("When a video ends:", selection: $advanceOnFinish) {
                Text("Play next video (this video only)").tag(true)
                Text("Loop video").tag(false)
            }
            .pickerStyle(.radioGroup)

            Toggle("Wrap around to first video after the queue ends", isOn: $wrapAround)
                .disabled(!advanceOnFinish)

            Toggle("Show video controls (play/pause, scrubber)", isOn: $showControls)

            Section("Experimental") {
                Toggle("Video desktop wallpaper", isOn: $viewModel.isWallpaperEnabled)
                Text("Plays the first visible video behind your desktop icons — muted and looping — and follows you across all desktops and fullscreen apps. Clicks pass through to the desktop.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
