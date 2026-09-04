import SwiftUI

@main
struct VideoMultiPlayerApp: App {
    @StateObject private var viewModel = LibraryViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            // Remove File > New Window
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            PlaybackSettingsView()
        }
    }
}
