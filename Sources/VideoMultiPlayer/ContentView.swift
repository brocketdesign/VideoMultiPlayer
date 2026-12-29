import SwiftUI
import AppKit
import QuartzCore

struct ContentView: View {
    @EnvironmentObject var viewModel: LibraryViewModel
    @State private var isFullScreen = false
    @State private var toolbarShown = true
    @State private var mouseMonitor: Any?
    @State private var revealTask: Task<Void, Never>?
    @State private var hideTask: Task<Void, Never>?
    @State private var window: NSWindow?

    /// Mouse must dwell this close to the top edge to reveal the toolbar…
    private let showZone: CGFloat = 24
    /// …for this long, so brushing past the top doesn't trigger it.
    private let revealDelay: TimeInterval = 0.5
    /// Once revealed, it stays while the mouse is within this band
    /// (covers the toolbar height plus slack)…
    private let keepZone: CGFloat = 110
    /// …and only hides after the mouse has been away this long.
    private let hideDelay: TimeInterval = 0.6

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 400)
        } detail: {
            VideoGridView()
        }
        .frame(minWidth: 900, minHeight: 580)
        .background(WindowAccessor { window = $0 })
        .overlay {
            if viewModel.previewVideo != nil {
                PreviewOverlay()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.previewVideo)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in
            isFullScreen = true
            toolbarShown = false
            revealTask?.cancel()
            hideTask?.cancel()
            applyChrome()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in
            isFullScreen = false
            toolbarShown = true
            applyChrome()
        }
        .onAppear(perform: installMouseMonitor)
        .onDisappear {
            if let monitor = mouseMonitor {
                NSEvent.removeMonitor(monitor)
                mouseMonitor = nil
            }
        }
    }

    // MARK: - Toolbar chrome

    private func applyChrome() {
        guard let window else { return }
        window.toolbar?.isVisible = !isFullScreen || toolbarShown
        window.titlebarAppearsTransparent = isFullScreen && !toolbarShown
    }

    private func revealToolbar() {
        guard let window, !toolbarShown else { return }
        toolbarShown = true
        window.titlebarAppearsTransparent = false
        window.toolbar?.isVisible = true
        animateToolbar(of: window, slideIn: true)
    }

    private func hideToolbar() {
        guard let window, toolbarShown else { return }
        toolbarShown = false
        animateToolbar(of: window, slideIn: false) {
            window.toolbar?.isVisible = false
            window.titlebarAppearsTransparent = true
        }
    }

    /// Slides the native titlebar/toolbar layer up or down.
    private func animateToolbar(of window: NSWindow, slideIn: Bool,
                                completion: (() -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            guard let content = window.contentView,
                  let bar = Self.titlebarContainer(in: content) else {
                completion?()
                return
            }
            bar.wantsLayer = true
            guard let layer = bar.layer, bar.frame.height > 0 else {
                completion?()
                return
            }
            let height = bar.frame.height
            let anim = CABasicAnimation(keyPath: "transform.translation.y")
            anim.fromValue = slideIn ? -height : 0
            anim.toValue = slideIn ? 0 : -height
            anim.duration = 0.3
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            if slideIn {
                layer.add(anim, forKey: "toolbarSlide")
                completion?()
            } else {
                CATransaction.begin()
                CATransaction.setCompletionBlock {
                    layer.removeAnimation(forKey: "toolbarSlide")
                    completion?()
                }
                layer.add(anim, forKey: "toolbarSlide")
                CATransaction.commit()
            }
        }
    }

    private static func titlebarContainer(in view: NSView) -> NSView? {
        if String(describing: type(of: view)).contains("Titlebar") { return view }
        for subview in view.subviews {
            if let found = titlebarContainer(in: subview) { return found }
        }
        return nil
    }

    // MARK: - Mouse monitor

    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .keyDown]
        ) { event in
            if event.type == .keyDown {
                return handleKeyDown(event) ?? event  // nil = consumed
            }
            updateToolbarReveal(for: event)
            return event
        }
    }

    /// Global shortcuts, independent of which subview has keyboard focus:
    /// digits toggle the main video, Shift+digit skips that video to its next,
    /// Space cycles the video count, arrows page.
    /// Physical top-row digit keys (layout-independent) → 1…4.
    /// Characters can't be used: Shift yields "!", """ (AZERTY), "@", etc. per layout.
    private let digitKeyCodes: [UInt16: Int] = [18: 1, 19: 2, 20: 3, 21: 4]

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        // Our keys are plain, or Shift+digit; everything else passes through
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard flags.subtracting(.shift).isEmpty,
              viewModel.previewVideo == nil else { return event }

        if let number = digitKeyCodes[event.keyCode], number <= viewModel.simultaneousCount {
            withAnimation(.easeInOut(duration: 0.25)) {
                if flags.contains(.shift) {
                    viewModel.videoDidFinish(lane: number - 1)  // skip to next video
                } else {
                    viewModel.toggleFocus(lane: number - 1)
                }
            }
            return nil
        }

        if event.keyCode == 49 && flags == .shift {  // Shift+Space: pause / play
            viewModel.togglePause()
            return nil
        }
        guard flags.isEmpty else { return event }
        if event.charactersIgnoringModifiers?.lowercased() == "b" {
            // Pointer in SwiftUI global coords (top-left origin of the window content)
            var pointer: CGPoint?
            if let content = event.window?.contentView {
                let p = content.convert(event.locationInWindow, from: nil)
                pointer = CGPoint(x: p.x, y: content.isFlipped ? p.y : content.bounds.height - p.y)
            }
            viewModel.toggleBookmarkHighlighted(pointer: pointer)
            return nil
        }
        if event.keyCode == 45 {  // N: new videos in every cell except the highlighted one
            withAnimation(.easeInOut(duration: 0.25)) {
                viewModel.refreshUnfocused()
            }
            return nil
        }
        if event.charactersIgnoringModifiers == " " {
            withAnimation(.easeInOut(duration: 0.25)) {
                viewModel.cycleSimultaneous()
            }
            return nil
        }
        switch event.keyCode {
        case 123: viewModel.goPrevious(); return nil  // left arrow
        case 124: viewModel.goNext(); return nil      // right arrow
        default: return event
        }
    }

    private func updateToolbarReveal(for event: NSEvent) {
        guard isFullScreen, let window = event.window, window == NSApp.mainWindow else { return }
        let height = window.frame.height
        let y = event.locationInWindow.y

        if !toolbarShown {
            // Reveal only after dwelling at the very top edge
            if y > height - showZone {
                if revealTask == nil {
                    revealTask = Task {
                        try? await Task.sleep(nanoseconds: UInt64(revealDelay * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        revealTask = nil
                        revealToolbar()
                    }
                }
            } else if y < height - showZone * 2, revealTask != nil {
                revealTask?.cancel()
                revealTask = nil
            }
        } else if y < height - keepZone {
            // Debounced hide: moves below the keep-zone reset the timer
            if hideTask == nil {
                hideTask = Task {
                    try? await Task.sleep(nanoseconds: UInt64(hideDelay * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    hideTask = nil
                    hideToolbar()
                }
            }
        } else {
            hideTask?.cancel()
            hideTask = nil
        }
    }
}

// MARK: - Window access helper

struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in
            onWindow(view?.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        onWindow(nsView.window)
    }
}
