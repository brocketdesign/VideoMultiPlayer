import SwiftUI

@main
struct VideoMultiPlayerApp: App {
    @StateObject private var viewModel = LibraryViewModel()
    @StateObject private var serverModel = ServerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(serverModel)
                .onAppear { serverModel.attach(to: viewModel) }
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            // Remove File > New Window
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            PlaybackSettingsView()
                .environmentObject(viewModel)
        }
    }
}
