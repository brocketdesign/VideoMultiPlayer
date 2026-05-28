import SwiftUI

struct ContentView: View {
    @EnvironmentObject var viewModel: LibraryViewModel

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 400)
        } detail: {
            VideoGridView()
        }
        .frame(minWidth: 900, minHeight: 580)
    }
}
