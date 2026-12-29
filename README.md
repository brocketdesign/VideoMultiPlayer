# Video Multi-Player

Watch your entire video library without the click-click-click. Point Video Multi-Player at any folder on your Mac and it plays your videos back-to-back and side-by-side — no opening files one at a time, no hunting through Finder, no losing your place.

![Four videos playing at once, with the library in the sidebar](docs/screenshots/grid-4.jpg)

## What you get

- **Stop opening videos individually.** Select a folder once and every video inside — including subfolders — becomes a self-running playlist. When one video ends, the next one starts on its own.
- **Watch more at once.** Play up to 4 videos simultaneously in a smart grid that reshapes itself around each video's aspect ratio, so you get minimal black bars whether your clips are landscape, portrait, or a mix.
- **Find anything fast.** Browse the whole library in the sidebar, shuffle everything into a random queue for discovery mode, and jump straight to any video with a single click.
- **Watch on your phone.** Flip on Mobile Access and open the shown link (or scan the QR code) on any phone or tablet on the same Wi-Fi: the same library in a responsive web player with 1–4 simultaneous videos, a shuffle toggle, an endless full-screen swipe feed for one-at-a-time watching, and controls that fade away during playback.
- **Keep the good ones.** Bookmark a video with `B`, then play only your bookmarks. Bookmarking moves the file into a `Bookmarked` folder inside your library; removing the bookmark moves it back.
- **Never touch the mouse.** Full keyboard control keeps your hands on the keys: page through the library, skip a video that's dragging, and change the grid size without breaking flow.
- **Pick up where you left off.** The app remembers your last folder and reopens it automatically on launch.

## Screenshots

| Two at once on the Mac | On your phone |
| --- | --- |
| <img src="docs/screenshots/grid-2.jpg" alt="Two widescreen videos stacked in the grid" width="620"> | <img src="docs/screenshots/phone.jpg" alt="Two videos playing in the mobile web player" width="200"> |

## Keyboard shortcuts

| Key | What it does |
| --- | --- |
| `←` / `→` | Previous / next page of videos |
| `1` – `4` | Expand (focus) or collapse that video slot |
| `Shift` + `1` – `4` | Skip that slot to its next video — the others keep playing |
| `Space` | Change how many videos play at once (1 → 2 → 3 → 4 → 1) |
| `Shift` + `Space` | Pause / resume every visible video |
| `B` | Bookmark the video under the pointer, or remove its bookmark |
| `N` | New videos in every slot except the highlighted one |

Shortcuts use the physical top-row number keys, so they work on any keyboard layout, including AZERTY.

## How it works in practice

1. **Choose a folder** — your library loads instantly, subfolders included, and sorts in natural order (Episode 2 before Episode 10).
2. **Pick your pace** — watch one video at a time, or fill the screen with 2, 3, or 4 at once. The grid rearranges live to fit whatever mix of aspect ratios you're watching.
3. **Let it run** — when a video finishes it advances to the next one in the queue, either everywhere at once or just that one slot (your choice in Settings). Pages can wrap around to the start for endless playback.
4. **Peek without losing your page** — click any video in the sidebar for a large preview with prev/next controls, or pop it out into a floating always-on-top window while the grid keeps playing behind it.
5. **Shuffle for discovery** — Random mode reshuffles your whole library into a fresh queue; no video repeats until you reshuffle.

## Watch on your phone

1. In the sidebar, switch on **Mobile Access**. The app starts a small local server and shows its address and a scannable QR code right in the sidebar, e.g. `http://192.168.1.10:8080` (ports 8080–8082 are tried in order). If the Mac's network address changes while the server is running, the link and QR code update automatically.
2. On your phone — connected to the same Wi-Fi — scan the QR code, or type the shown address into the browser. (The QR button shows a larger version.)
3. Pick a video from the drawer (or search for it) and it starts playing; tap **1 / 2 / 3 / 4** to watch that many videos side by side, and page through the queue with Prev / Next. Tap the padlock on a card to lock it: locked cards keep their video when you page (or when they end) while the unlocked ones move on — handy for keeping one video fixed while browsing the rest.
4. With **1** selected, the player becomes a full-screen vertical feed: swipe up or down to move between videos, and it wraps around the library endlessly in both directions.
5. Tap the shuffle icon in the header to play the library in random order (tap again for sequential); it's separate from the loop toggle next to it.
6. As soon as a video starts playing, the header, paging, and labels fade away for full-screen viewing. Tap the floating button in the top-right corner to bring them back — and again to fade them out.
7. When you're done, switch Mobile Access off and the server stops.

Notes:

- The phone and the Mac must be on the same network. The first start may ask you to allow incoming connections in the macOS firewall.
- The web player works best with formats mobile browsers can decode natively: **mp4/m4v (H.264/HEVC), mov, webm, 3gp**. Other formats (mkv, avi, wmv, …) are still listed — shown dimmed — but likely won't play on the phone.
- The server only runs while Mobile Access is on, serves nothing outside your selected folder, and is reachable only from your local network — but anyone on that network can open it while it's running, so turn it off when you're not using it.
- Changing the folder or adding files on the Mac updates the phone's library automatically (tap ↻ in the drawer if it was already open).
- In the one-video feed, each video you scroll to starts playing by itself; mobile browsers sometimes only allow that silently — if it comes up muted, tap the speaker icon in the player controls once and the following videos will try sound first.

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

## Tests

This repo is built with the Command Line Tools toolchain, which ships neither XCTest nor an importable swift-testing, so the server's test suite runs as a plain executable:

```bash
swift run VideoServerTestHarness
```

It exercises range requests, the library API, percent-encoded filenames, HEAD, path traversal rejection, and live library pushes against a real socket.

## Project layout

```
Sources/VideoMultiPlayerCore/     # Shared logic, usable outside the app
├── LocalVideoServer.swift        # HTTP server: ranges, keep-alive, JSON API
├── QRCode.swift                  # QR code for the Mobile Access link
└── WebPage.swift                 # Embedded mobile web player (single page)
Sources/VideoMultiPlayer/
├── VideoMultiPlayerApp.swift     # @main entry point
├── VideoItem.swift               # Model
├── LibraryViewModel.swift        # State / queue management
├── ServerViewModel.swift         # Mobile Access toggle, URL, QR code
├── ContentView.swift             # NavigationSplitView root + keyboard handling
├── SidebarView.swift             # Left panel: controls + library list
├── VideoGridView.swift           # Right panel: video grid
├── VideoPlayerCell.swift         # AVPlayerView wrapper + PlayerHolder
├── DynamicGridLayout.swift       # Aspect-aware slot arrangement engine
├── PlaybackSettings.swift        # User-facing playback settings
├── PreviewOverlay.swift          # Quick preview + floating video window
└── VideoWallpaperController.swift # Experimental video desktop wallpaper
Tests/VideoServerTestHarness/     # Runnable server test suite
```

## Screenshot credits

The screenshots show cropped and slowed-down excerpts from the Blender Foundation's open movies: [Big Buck Bunny](https://peach.blender.org), [Sintel](https://durian.blender.org) and [Tears of Steel](https://mango.blender.org) ([CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)), and [Elephants Dream](https://orange.blender.org) ([CC BY 2.5](https://creativecommons.org/licenses/by/2.5/)). © Blender Foundation.
