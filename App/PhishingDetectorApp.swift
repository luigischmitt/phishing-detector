import SwiftUI

@main
struct PhishingDetectorApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(state: state)
        } label: {
            Image(systemName: state.status.isPaused ? "pause.circle" : "fish")
        }
    }
}
