import AppKit
import SwiftUI

/// Owns the History window, opened from the menu.
@MainActor
final class HistoryWindow {
    private let state: AppState
    private var window: NSWindow?

    init(state: AppState) {
        self.state = state
    }

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: HistoryView(state: state).modelContainer(state.history.container))
            let window = NSWindow(contentViewController: hosting)
            window.title = String(localized: "History")
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.setContentSize(NSSize(width: 620, height: 460))
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
