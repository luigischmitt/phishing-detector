import SwiftUI

@main
struct PhishingDetectorApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent(state: state)
        } label: {
            MenuBarIcon.image(paused: state.isSleeping)
        }
    }
}
