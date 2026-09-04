# Video Multi-Player

Watch your entire video library without the click-click-click. Point Video Multi-Player at any folder on your Mac and it plays your videos back-to-back and side-by-side — no opening files one at a time, no hunting through Finder, no losing your place.

## What you get

- **Stop opening videos individually.** Select a folder once and every video inside — including subfolders — becomes a self-running playlist. When one video ends, the next one starts on its own.
- **Watch more at once.** Play up to 4 videos simultaneously in a smart grid that reshapes itself around each video's aspect ratio, so you get minimal black bars whether your clips are landscape, portrait, or a mix.
- **Find anything fast.** Browse the whole library in the sidebar, shuffle everything into a random queue for discovery mode, and jump straight to any video with a single click.
- **Never touch the mouse.** Full keyboard control keeps your hands on the keys: page through the library, skip a video that's dragging, and change the grid size without breaking flow.
- **Pick up where you left off.** The app remembers your last folder and reopens it automatically on launch.

## Keyboard shortcuts

| Key | What it does |
| --- | --- |
| `←` / `→` | Previous / next page of videos |
| `1` – `4` | Expand (focus) or collapse that video slot |
| `Shift` + `1` – `4` | Skip that slot to its next video — the others keep playing |
| `Space` | Change how many videos play at once (1 → 2 → 3 → 4 → 1) |

Shortcuts use the physical top-row number keys, so they work on any keyboard layout, including AZERTY.

## How it works in practice

1. **Choose a folder** — your library loads instantly, subfolders included, and sorts in natural order (Episode 2 before Episode 10).
2. **Pick your pace** — watch one video at a time, or fill the screen with 2, 3, or 4 at once. The grid rearranges live to fit whatever mix of aspect ratios you're watching.
3. **Let it run** — when a video finishes it advances to the next one in the queue, either everywhere at once or just that one slot (your choice in Settings). Pages can wrap around to the start for endless playback.
4. **Peek without losing your page** — click any video in the sidebar for a large preview with prev/next controls, or pop it out into a floating always-on-top window while the grid keeps playing behind it.
5. **Shuffle for discovery** — Random mode reshuffles your whole library into a fresh queue; no video repeats until you reshuffle.

## Supported formats

mp4, mov, m4v, avi, mkv, wmv, flv, webm, ts, mts, mpg, mpeg, 3gp, asf, rm, rmvb, vob

## Requirements

- macOS 14 (Sonoma) or later
- Swift 5.9+ / Xcode 15+

## Run

```bash
swift run
```

Or open `Package.swift` in Xcode and press ⌘R.

## Project layout

```
Sources/VideoMultiPlayer/
├── VideoMultiPlayerApp.swift   # @main entry point
├── VideoItem.swift             # Model
├── LibraryViewModel.swift      # State / queue management
├── ContentView.swift           # NavigationSplitView root + keyboard handling
├── SidebarView.swift           # Left panel: controls + library list
├── VideoGridView.swift         # Right panel: video grid
├── VideoPlayerCell.swift       # AVPlayerView wrapper + PlayerHolder
├── DynamicGridLayout.swift     # Aspect-aware slot arrangement engine
├── PlaybackSettings.swift      # User-facing playback settings
└── PreviewOverlay.swift        # Quick preview + floating video window
```
