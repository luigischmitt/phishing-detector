import Testing
@testable import PhishingDetector

@Suite("PermissionSnapshot.isReady")
struct PermissionSnapshotTests {
    private func snapshot(ax: Bool = true, safari: BrowserAutomation = .notInstalled, chrome: BrowserAutomation = .notInstalled) -> PermissionSnapshot {
        PermissionSnapshot(accessibilityGranted: ax, browsers: [.safari: safari, .chrome: chrome])
    }

    @Test func notReadyWithoutAccessibility() {
        #expect(!snapshot(ax: false, safari: .granted).isReady)
    }

    @Test func readyWithAccessibilityAndOneGrantedBrowser() {
        #expect(snapshot(safari: .granted, chrome: .denied).isReady)
    }

    @Test func notReadyWhenEveryAnswerableBrowserIsDenied() {
        #expect(!snapshot(safari: .denied, chrome: .notDetermined).isReady)
    }

    @Test func notReadyWhenOnlyBrowserIsUndecided() {
        #expect(!snapshot(safari: .notDetermined).isReady)
    }

    @Test func browsersWeCannotAskDoNotBlock() {
        #expect(snapshot(safari: .notRunning, chrome: .notInstalled).isReady)
    }

    @Test func closedBrowserDoesNotRescueADeniedOne() {
        #expect(!snapshot(safari: .denied, chrome: .notRunning).isReady)
    }
}
