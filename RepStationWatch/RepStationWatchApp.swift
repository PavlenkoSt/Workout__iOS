import SwiftUI

@main
struct RepStationWatchApp: App {
    @State private var store = WatchStore.live()

    var body: some Scene {
        WindowGroup {
            StartView(store: store)
                .preferredColorScheme(.dark)
                .task { store.start() }
        }
    }
}
