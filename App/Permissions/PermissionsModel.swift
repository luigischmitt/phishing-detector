import AppKit
import Observation

@MainActor
@Observable
final class PermissionsModel {
    private(set) var snapshot = PermissionSnapshot.unknown
    /// Called whenever the snapshot changes.
    @ObservationIgnored var onChange: (() -> Void)?

    private var pollTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private static let grantedKey = "grantedBrowsers"

    /// Browsers that were granted the last time they were open. A closed browser
    /// can't be queried, so we keep trusting the last answer.
    private var knownGranted: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.grantedKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.grantedKey) }
    }

    init() {
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let names: [(NotificationCenter, Notification.Name)] = [
            (center, NSApplication.didBecomeActiveNotification), // back from System Settings
            (workspace, NSWorkspace.didLaunchApplicationNotification), // a browser was opened
        ]
        for (source, name) in names {
            observers.append(source.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
        refresh()
    }

    /// Re-reads every permission without prompting.
    func refresh() {
        var browsers: [Browser: BrowserAutomation] = [:]
        var granted = knownGranted
        for browser in Browser.allCases {
            var state = PermissionChecker.automation(for: browser, ask: false)
            switch state {
            case .granted: granted.insert(browser.bundleID)
            case .denied: granted.remove(browser.bundleID)
            case .notRunning where granted.contains(browser.bundleID): state = .granted
            default: break
            }
            browsers[browser] = state
        }
        knownGranted = granted
        let new = PermissionSnapshot(
            accessibilityGranted: PermissionChecker.isAccessibilityGranted(),
            browsers: browsers,
            screenRecordingGranted: PermissionChecker.isScreenRecordingGranted()
        )
        if new != snapshot {
            snapshot = new
            onChange?()
        }
    }

    // MARK: - Requests

    func requestAccessibility() {
        PermissionChecker.promptForAccessibility()
        PermissionChecker.openAccessibilitySettings()
    }

    /// Asks the system for Automation access to a browser, opening it first if needed.
    func requestAutomation(for browser: Browser) async {
        if !PermissionChecker.isRunning(browser), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleID) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
            try? await Task.sleep(for: .seconds(1)) // let it finish launching
        }
        let result = await Task.detached { PermissionChecker.automation(for: browser, ask: true) }.value
        if result == .denied { PermissionChecker.openAutomationSettings() }
        refresh()
    }

    /// The first time this shows the system dialog; later, macOS only lets the user flip it in Settings.
    func requestScreenRecording() {
        PermissionChecker.requestScreenRecording()
        PermissionChecker.openScreenRecordingSettings()
        refresh()
    }

    func openAutomationSettings() {
        PermissionChecker.openAutomationSettings()
    }

    // MARK: - Polling (only while the onboarding window is open)

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.refresh()
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }
}
