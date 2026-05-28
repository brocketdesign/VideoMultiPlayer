# Video Multi-Player

A macOS split-view app that plays multiple videos simultaneously.

## Requirements
- macOS 14 (Sonoma) or later
- Swift 5.9+ / Xcode 15+

## Features
- **1–4 simultaneous videos** in a responsive grid (1×1, 2×1, or 2×2)
- **Sequential & Random modes** — the queue is built once; no video repeats until you reshuffle
- **Click any video** in the sidebar to jump directly to its page
- **Prev / Next navigation** advances by the current simultaneous count
- **Reshuffle button** (random mode only) rebuilds a fresh random order
- **Keyboard navigation**: ← / → arrow keys
- Videos **loop** automatically

## Run

```bash
cd ~/VideoMultiPlayer
swift run
```

## Project layout

```
Sources/VideoMultiPlayer/
├── VideoMultiPlayerApp.swift   # @main entry point
├── VideoItem.swift             # Model
├── LibraryViewModel.swift      # State / queue management
├── ContentView.swift           # NavigationSplitView root
├── SidebarView.swift           # Left panel: controls + library list
├── VideoGridView.swift         # Right panel: video grid
└── VideoPlayerCell.swift       # AVPlayerView wrapper + PlayerHolder
```
