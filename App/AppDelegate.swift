import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let onboardingShownKey = "onboardingShown"

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.onboardingShownKey) else { return }
        defaults.set(true, forKey: Self.onboardingShownKey)
        AppState.shared.showPermissions()
    }
}
