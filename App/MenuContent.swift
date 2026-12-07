import SwiftUI

struct MenuContent: View {
    let state: AppState

    var body: some View {
        Text(statusText)
        Text(listsText)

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
        Button("Google Safe Browsing…") { state.showSafeBrowsing() }
        Button("Update phishing lists") { Task { await state.feeds.update(force: true) } }
            .disabled(state.feeds.isUpdating)
        Button("Test alert") { state.showTestAlert() }

        Button("History…") { state.showHistory() }

        Divider()

        Button("Quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var listsText: LocalizedStringKey {
        if state.feeds.isUpdating { return "Updating phishing lists…" }
        guard let date = state.feeds.lastUpdated else { return "Phishing lists: not downloaded yet" }
        return "Lists updated \(date.formatted(.relative(presentation: .named)))"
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
