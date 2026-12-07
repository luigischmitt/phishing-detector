import AppKit
import CoreGraphics
import Detection

/// Text read by OCR from a window that had none to offer through Accessibility.
struct OCREvent: Sendable {
    let appName: String
    let message: EmailMessage
    let lines: Int
    let captureTime: Duration
    let ocrTime: Duration
}

/// Layer 4: the fallback for windows without accessible text (a PDF or image in Preview,
/// some apps). For the front app only, after a debounced window or title change, it first
/// asks Accessibility; only when that comes back nearly empty, Screen Recording is granted
/// and the window looks different from last time does it run OCR.
///
/// Never asks for permission itself; never logs the text outside debug builds.
@MainActor
final class OCRMonitor {
    let events: AsyncStream<OCREvent>

    private let continuation: AsyncStream<OCREvent>.Continuation
    private let reader: OCRReader
    private let extractor = ScreenTextExtractor(maxNodes: 1_500, maxDepth: 40, maxCharacters: 2_000)
    private let isScreenRecordingGranted: () -> Bool
    private var isEnabled = false
    private var current: (bundleID: String, name: String, pid: pid_t)?
    private var watcher: AccessibilityWatcher?
    private var debounceTask: Task<Void, Never>?
    private var isReading = false
    private var activationObserver: NSObjectProtocol?

    /// Longer than the other monitors: OCR is the expensive layer.
    private static let debounce: Duration = .seconds(1)

    init(reader: OCRReader = OCRReader(), isScreenRecordingGranted: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() }) {
        self.reader = reader
        self.isScreenRecordingGranted = isScreenRecordingGranted
        (events, continuation) = AsyncStream.makeStream(of: OCREvent.self, bufferingPolicy: .bufferingNewest(2))
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.frontmostChanged(to: app) }
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            frontmostChanged(to: NSWorkspace.shared.frontmostApplication)
        } else {
            detach()
        }
    }

    private func frontmostChanged(to app: NSRunningApplication?) {
        guard isEnabled else { return }
        guard let app, let bundleID = app.bundleIdentifier, !OCRPolicy.excludedBundleIDs.contains(bundleID) else { return detach() }
        guard current?.pid != app.processIdentifier else { return }

        detach()
        current = (bundleID, app.localizedName ?? bundleID, app.processIdentifier)
        watcher = AccessibilityWatcher(pid: app.processIdentifier) { [weak self] in self?.scheduleRead() }
        scheduleRead()
    }

    private func detach() {
        debounceTask?.cancel()
        watcher?.stop()
        debounceTask = nil
        watcher = nil
        current = nil
        reader.reset()
    }

    private func scheduleRead() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            await self?.read()
        }
    }

    private func read() async {
        // One OCR at a time; a change during it is caught by the next event.
        guard isEnabled, !isReading, let target = current else { return }
        let accessible = AXElementNode.focusedWindow(pid: target.pid).map { extractor.extract(from: $0).text.count } ?? 0
        guard OCRPolicy.shouldRun(bundleID: target.bundleID, accessibleCharacters: accessible, screenRecordingGranted: isScreenRecordingGranted())
        else { return }

        isReading = true
        defer { isReading = false }
        guard let result = await reader.read(pid: target.pid),
              isEnabled, current?.pid == target.pid,
              result.text.count >= OCRPolicy.minimumAccessibleCharacters
        else { return }
        continuation.yield(OCREvent(
            appName: target.name, message: EmailMessage(plainText: result.text),
            lines: result.lines, captureTime: result.captureTime, ocrTime: result.ocrTime
        ))
    }
}
