import SwiftUI

struct MenuContent: View {
    let state: AppState

    var body: some View {
        Text(statusText)

        Divider()

        if state.status.isPaused {
            Button("Resume") { state.resume() }
        } else {
            Menu("Pause") {
                Button("15 minutes") { state.pause(for: 15 * 60) }
                Button("1 hour") { state.pause(for: 60 * 60) }
                Button("Until the app restarts") { state.pause(for: nil) }
            }
        }

        Button("Permissions…") { state.showPermissions() }
        Button("Test alert") { state.showTestAlert() }

        Button("History") {}
            .disabled(true) // Placeholder until the history issue lands.

        Divider()

        Button("Quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var statusText: LocalizedStringKey {
        if !state.permissions.snapshot.isReady { return "Sleeping: permissions needed" }
        switch state.status {
        case .active: return "Active"
        case .paused(until: .some(let date)): return "Paused until \(date.formatted(date: .omitted, time: .shortened))"
        case .paused(until: .none): return "Paused"
        }
    }
}
