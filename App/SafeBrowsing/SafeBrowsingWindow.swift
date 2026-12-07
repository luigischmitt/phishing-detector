import AppKit
import SwiftUI

@MainActor
final class SafeBrowsingWindow {
    private let model: SafeBrowsingModel
    private var window: NSWindow?

    init(model: SafeBrowsingModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SafeBrowsingSettingsView(model: model)))
            window.title = String(localized: "Google Safe Browsing")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
