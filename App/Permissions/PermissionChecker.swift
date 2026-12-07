import ApplicationServices
import AppKit

/// Thin wrappers over the macOS permission APIs. No state; see `PermissionsModel`.
enum PermissionChecker {
    static func isAccessibilityGranted() -> Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system dialog that sends the user to Accessibility settings.
    static func promptForAccessibility() {
        // Literal instead of `kAXTrustedCheckOptionPrompt`: that global isn't concurrency-safe in Swift 6.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Never prompts.
    static func isScreenRecordingGranted() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Shows the system dialog once; after a denial macOS only offers System Settings.
    /// Only ever called from the onboarding button.
    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    static func isInstalled(_ browser: Browser) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleID) != nil
    }

    static func isRunning(_ browser: Browser) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleID).isEmpty
    }

    /// Reads the Automation permission for a browser.
    ///
    /// With `ask: true` and an undecided permission this shows the system dialog and
    /// blocks until the user answers, so never call it on the main thread.
    nonisolated static func automation(for browser: Browser, ask: Bool) -> BrowserAutomation {
        guard isInstalled(browser) else { return .notInstalled }
        guard isRunning(browser) else { return .notRunning }

        let target = NSAppleEventDescriptor(bundleIdentifier: browser.bundleID)
        let wildcard: UInt32 = 0x2A2A_2A2A // '****': any event
        let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, wildcard, wildcard, ask)
        switch status {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(errAEEventWouldRequireUserConsent): return .notDetermined
        default: return .notRunning // procNotFound and anything unexpected: can't tell
        }
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openAutomationSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    private static func open(_ url: String) {
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}
