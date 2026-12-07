import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let onboardingShownKey = "onboardingShown"

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        // `-test-alert` shows the fish right away, to try the panel without the menu.
        if CommandLine.arguments.contains("-test-alert") { AppState.shared.showTestAlert() }
        // `-show-history` opens the History window, to check it without the menu.
        if CommandLine.arguments.contains("-show-history") { AppState.shared.showHistory() }
        #endif
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.onboardingShownKey) else { return }
        defaults.set(true, forKey: Self.onboardingShownKey)
        AppState.shared.showPermissions()
    }
}
