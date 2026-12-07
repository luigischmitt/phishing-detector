import AppKit
import CoreGraphics
import ScreenCaptureKit

/// Takes a picture of one app's front window. Tests use fakes; never call the real one
/// without Screen Recording permission (it would prompt).
protocol WindowCapturing: Sendable {
    func captureFrontWindow(of pid: pid_t) async throws -> CGImage?
}

/// ScreenCaptureKit capture of a single window. The filter holds only that window, so the
/// fish's own panel (or anything on top) never ends up in the picture.
struct ScreenCaptureKitCapturer: WindowCapturing {
    /// Larger windows are scaled down to this width: plenty for OCR, cheaper to read.
    var maxWidth: CGFloat = 2_000

    func captureFrontWindow(of pid: pid_t) async throws -> CGImage? {
        // Belt and braces: asking for shareable content without permission shows the prompt.
        guard CGPreflightScreenCaptureAccess(), let windowID = Self.frontWindowID(of: pid) else { return nil }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == windowID }) else { return nil }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = min(CGFloat(filter.pointPixelScale), maxWidth / max(filter.contentRect.width, 1))
        config.width = Int(filter.contentRect.width * scale)
        config.height = Int(filter.contentRect.height * scale)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// The app's topmost normal window. Reads owners and bounds only: no permission needed.
    static func frontWindowID(of pid: pid_t) -> CGWindowID? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        return list.first {
            ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0
        }?[kCGWindowNumber as String] as? CGWindowID
    }
}
