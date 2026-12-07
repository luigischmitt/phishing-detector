import AppKit
import SwiftUI

/// Shows the fish in a floating panel that never takes focus from what the user is doing.
@MainActor
final class MascotController {
    private var gate = AlertGate()
    private var panel: MascotPanel?
    private var model: MascotAlertModel?
    private var dismissTask: Task<Void, Never>?
    /// Told once what the user did with the alert on screen.
    private var onResult: ((AlertAction) -> Void)?

    /// How long it stays when nobody touches it. The clock stops while the mouse is over it.
    private static let visibleFor: TimeInterval = 15

    /// Returns whether the fish showed up. `force` skips the "already shown" memory, for
    /// the menu's test alert. `onResult` hears what the user did, once.
    @discardableResult
    func show(_ alert: MascotAlert, force: Bool = false, onResult: ((AlertAction) -> Void)? = nil) -> Bool {
        if !force, !gate.shouldShow(alert) { return false }
        closeNow()
        self.onResult = onResult

        let model = MascotAlertModel(alert: alert)
        let view = MascotAlertView(
            model: model,
            onGotIt: { [weak self] in self?.dismiss(.gotIt) },
            onSafe: { [weak self] in self?.dismiss(.markedSafe) }
        )
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize

        let panel = MascotPanel(contentRect: NSRect(origin: .zero, size: size))
        panel.contentView = hosting
        panel.setFrameOrigin(Self.origin(for: size))
        panel.orderFrontRegardless()
        self.panel = panel
        self.model = model

        // One frame later, so the swim-in animates from the off-screen position.
        DispatchQueue.main.async { model.isPresented = true }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: "\(alert.title) \(alert.host)",
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        startDismissTimer()
        return true
    }

    /// Swims out, then closes.
    func dismiss(_ action: AlertAction = .noAnswer) {
        finish(action)
        dismissTask?.cancel()
        guard let model, let panel else { return }
        model.isPresented = false
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            if self?.panel === panel { self?.closeNow() }
        }
    }

    private func finish(_ action: AlertAction) {
        let onResult = self.onResult
        self.onResult = nil
        onResult?(action)
    }

    /// An alert replaced before anyone answered keeps `.noAnswer`.
    private func closeNow() {
        onResult = nil
        dismissTask?.cancel()
        panel?.orderOut(nil)
        panel = nil
        model = nil
    }

    private func startDismissTimer() {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            var remaining = Self.visibleFor
            while remaining > 0 {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self, let model = self.model else { return }
                if !model.isHovering { remaining -= 0.25 }
            }
            self?.dismiss(.timedOut)
        }
    }

    // MARK: - Placement

    /// Top-right corner of the screen the user is working on (just under the menu bar),
    /// flush with the edge so the fish swims in from it.
    private static func origin(for size: NSSize) -> NSPoint {
        let area = activeScreen().visibleFrame
        return NSPoint(x: area.maxX - size.width, y: area.maxY - size.height)
    }

    /// The screen showing the front app's top window, else the one under the mouse.
    private static func activeScreen() -> NSScreen {
        if let frame = frontWindowFrame(),
           let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }) {
            return screen
        }
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// The front app's topmost normal window, in AppKit screen coordinates. Needs no
    /// Screen Recording permission: only owner and bounds are read, never contents.
    private static func frontWindowFrame() -> CGRect? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        for info in list where (info[kCGWindowOwnerPID as String] as? pid_t) == pid && (info[kCGWindowLayer as String] as? Int) == 0 {
            guard let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"]
            else { continue }
            // Quartz puts the origin at the top-left of the main display; AppKit at the bottom-left.
            let mainHeight = NSScreen.screens[0].frame.height
            return CGRect(x: x, y: mainHeight - y - h, width: w, height: h)
        }
        return nil
    }
}

/// Borderless, transparent, above other windows, on every Space and over full-screen apps,
/// and never key or main: clicking its buttons doesn't pull focus from the browser.
final class MascotPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false // the bubble draws its own
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
