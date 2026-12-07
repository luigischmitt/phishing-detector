import Foundation

/// When OCR is worth its cost. Pure, so it's tested without a screen.
enum OCRPolicy {
    /// Accessible text shorter than this means the window shows little as text: an image,
    /// a scanned PDF, a canvas. Matches the email reader's floor.
    static let minimumAccessibleCharacters = 80

    /// Apps that are watched another way (browsers by URL, Mail by Accessibility), our own,
    /// and ones whose screen we never want to read (secrets, system UI).
    static let excludedBundleIDs: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "com.apple.mail",
        "dev.luigischmitt.PhishingDetector",
        "com.apple.keychainaccess", "com.apple.Passwords", "com.1password.1password", "com.agilebits.onepassword7",
        "com.bitwarden.desktop", "com.apple.systempreferences", "com.apple.loginwindow", "com.apple.ScreenSaver.Engine",
    ]

    static func shouldRun(bundleID: String?, accessibleCharacters: Int, screenRecordingGranted: Bool) -> Bool {
        guard screenRecordingGranted, let bundleID, !excludedBundleIDs.contains(bundleID) else { return false }
        return accessibleCharacters < minimumAccessibleCharacters
    }
}
