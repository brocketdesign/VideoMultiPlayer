import AppKit
import AVFoundation

/// EXPERIMENTAL — plays a video behind the desktop icons as a live wallpaper.
///
/// The window sits at the system desktop level (above the wallpaper picture,
/// below the desktop icons), lets clicks pass through, and joins every Space,
/// so the video follows the user across all desktops and stays present over
/// fullscreen apps.
///
/// Experimental limitations, kept simple until the feature proves out:
/// - Covers the main display only.
/// - Video is muted and loops forever (wallpaper behavior).
/// - Refits to the main screen on display changes; no per-display tiling.
@MainActor
final class VideoWallpaperController {
    private let queuePlayer = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var currentURL: URL?
    private let window: NSWindow
    private var screenChangeObserver: NSObjectProtocol?

    var isActive = false

    init() {
        let playerLayer = AVPlayerLayer()
        playerLayer.player = queuePlayer
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.backgroundColor = NSColor.black.cgColor

        window = NSWindow(
            contentRect: NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = WallpaperContentLayerView(playerLayer: playerLayer)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false

        // Resolution changes / display swaps shouldn't leave a stale-size wallpaper.
        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.fitToMainScreen() }
        }
    }

    deinit {
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
        }
    }

    /// Shows the wallpaper and loops `url`. Calling again with the same URL is a
    /// no-op so grid navigation doesn't restart playback.
    func show(url: URL) {
        if !isActive {
            window.orderFrontRegardless()
            isActive = true
        }
        guard currentURL != url else { return }
        currentURL = url
        // AVPlayerLooper must be torn down before its player's items change.
        looper?.disableLooping()
        looper = nil
        queuePlayer.removeAllItems()
        looper = AVPlayerLooper(player: queuePlayer, templateItem: AVPlayerItem(url: url))
        queuePlayer.play()
    }

    func hide() {
        guard isActive else { return }
        looper?.disableLooping()
        looper = nil
        queuePlayer.removeAllItems()
        queuePlayer.pause()
        currentURL = nil
        window.orderOut(nil)
        isActive = false
    }

    private func fitToMainScreen() {
        guard isActive, let frame = NSScreen.main?.frame else { return }
        window.setFrame(frame, display: true)
    }
}

/// Layer-backed content view that keeps the player layer sized to the window.
private final class WallpaperContentLayerView: NSView {
    private let playerLayer: AVPlayerLayer

    init(playerLayer: AVPlayerLayer) {
        self.playerLayer = playerLayer
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}
