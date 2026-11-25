import SwiftUI

@main
struct PhishingDetectorApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(state: state)
        } label: {
            MenuBarIcon.image(paused: state.status.isPaused)
        }
    }
}
