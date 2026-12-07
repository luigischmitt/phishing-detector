import CoreGraphics
import Foundation

/// Capture → change check → OCR, with each step injectable.
@MainActor
final class OCRReader {
    struct Result: Equatable {
        let text: String
        let lines: Int
        let captureTime: Duration
        let ocrTime: Duration
    }

    private let capturer: any WindowCapturing
    private let recognizer: any TextRecognizing
    private var changes = ImageChangeDetector()
    private var lastPID: pid_t?

    init(capturer: any WindowCapturing = ScreenCaptureKitCapturer(), recognizer: any TextRecognizing = VisionTextRecognizer()) {
        self.capturer = capturer
        self.recognizer = recognizer
    }

    /// `nil` when nothing could be captured or the window looks the same as last time.
    func read(pid: pid_t) async -> Result? {
        if pid != lastPID {
            changes.reset()
            lastPID = pid
        }
        let clock = ContinuousClock()
        let start = clock.now
        guard let image = try? await capturer.captureFrontWindow(of: pid) else { return nil }
        let captured = clock.now
        guard changes.hasChanged(image) else { return nil }
        guard let lines = try? await recognizer.recognize(image) else { return nil }
        return Result(text: lines.joined(separator: "\n"), lines: lines.count, captureTime: captured - start, ocrTime: clock.now - captured)
    }

    func reset() {
        changes.reset()
        lastPID = nil
    }
}
