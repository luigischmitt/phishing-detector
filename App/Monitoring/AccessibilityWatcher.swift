import ApplicationServices

/// Calls `onChange` when the watched app's focused window, or that window's title,
/// changes. In a browser that's switching tabs, navigating and switching windows.
/// With `watchContent`, also when the window's contents change (a new email shown in
/// Mail keeps the same title), so callers should debounce.
///
/// Event-driven: it costs nothing while nothing happens. Must be created and
/// stopped on the main thread; fails (returns `nil`) without Accessibility access.
@MainActor
final class AccessibilityWatcher {
    private let appElement: AXUIElement
    private let onChange: () -> Void
    private var observer: AXObserver?
    private var watchedWindow: AXUIElement?

    // Literals instead of the kAX… globals, which aren't concurrency-safe in Swift 6.
    private static let focusedWindowChanged = "AXFocusedWindowChanged" as CFString
    private static let mainWindowChanged = "AXMainWindowChanged" as CFString
    private static let titleChanged = "AXTitleChanged" as CFString
    private static let contentNotifications = ["AXValueChanged", "AXLayoutChanged", "AXSelectedChildrenChanged", "AXSelectedRowsChanged"] as [CFString]
    private let watchContent: Bool

    init?(pid: pid_t, watchContent: Bool = false, onChange: @escaping () -> Void) {
        guard AXIsProcessTrusted() else { return nil }
        appElement = AXUIElementCreateApplication(pid)
        self.onChange = onChange
        self.watchContent = watchContent

        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let watcher = Unmanaged<AccessibilityWatcher>.fromOpaque(refcon).takeUnretainedValue()
            // The run loop source below lives on the main run loop, so this is the main thread.
            MainActor.assumeIsolated { watcher.handle(notification) }
        }
        var created: AXObserver?
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return nil }
        observer = created

        let context = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(created, appElement, Self.focusedWindowChanged, context)
        AXObserverAddNotification(created, appElement, Self.mainWindowChanged, context)
        if watchContent {
            // Registered on the app, these cover every element in it.
            for name in Self.contentNotifications { AXObserverAddNotification(created, appElement, name, context) }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .defaultMode)
        watchFocusedWindow()
    }

    func stop() {
        guard let observer else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        self.observer = nil
        watchedWindow = nil
    }

    private func handle(_ notification: CFString) {
        if notification == Self.focusedWindowChanged || notification == Self.mainWindowChanged {
            watchFocusedWindow()
        }
        onChange()
    }

    /// Title changes are reported by the window itself, so follow the focused window.
    private func watchFocusedWindow() {
        guard let observer else { return }
        if let old = watchedWindow {
            AXObserverRemoveNotification(observer, old, Self.titleChanged)
            watchedWindow = nil
        }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, "AXFocusedWindow" as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return }
        let window = value as! AXUIElement // checked by the type ID above
        let context = Unmanaged.passUnretained(self).toOpaque()
        if AXObserverAddNotification(observer, window, Self.titleChanged, context) == .success {
            watchedWindow = window
        }
    }
}
