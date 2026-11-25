import AppKit
import SwiftUI

/// Owns the permissions window. A plain NSWindow, so it can be opened from the
/// app delegate and from the menu alike.
@MainActor
final class OnboardingWindow: NSObject, NSWindowDelegate {
    private let permissions: PermissionsModel
    private var window: NSWindow?

    init(permissions: PermissionsModel) {
        self.permissions = permissions
    }

    func show() {
        permissions.refresh()
        permissions.startPolling()

        if window == nil {
            let hosting = NSHostingController(rootView: OnboardingView(permissions: permissions) { [weak self] in
                self?.window?.close()
            })
            let window = NSWindow(contentViewController: hosting)
            window.title = String(localized: "Permissions")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        permissions.stopPolling()
    }
}
