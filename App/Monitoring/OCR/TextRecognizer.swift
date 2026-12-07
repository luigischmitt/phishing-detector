import CoreGraphics
import Foundation
import Vision

/// Reads text out of an image. `VisionTextRecognizer` is the real one; tests can pass fakes.
protocol TextRecognizing: Sendable {
    /// Lines in reading order (top to bottom, then left to right).
    func recognize(_ image: CGImage) async throws -> [String]
}

/// On-device OCR with Vision, in Brazilian Portuguese and English. Runs on the Neural Engine.
struct VisionTextRecognizer: TextRecognizing {
    enum Level: String, CaseIterable, Sendable {
        case fast
        case accurate
    }

    var level: Level = .accurate

    func recognize(_ image: CGImage) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = level == .fast ? .fast : .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "pt-BR"), Locale.Language(identifier: "en-US")]
        // Correction "fixes" lookalike domains into real words, which is exactly what we must see.
        request.usesLanguageCorrection = false
        let observations = try await request.perform(on: image)
        var lines: [Line] = []
        for observation in observations {
            guard let text = observation.topCandidates(1).first?.string, !text.isEmpty else { continue }
            lines.append(Line(box: observation.boundingRegion.boundingBox.cgRect, text: text))
        }
        return lines.sorted(by: Line.readingOrder).map(\.text)
    }

    private struct Line {
        let box: CGRect
        let text: String

        /// Vision's origin is bottom-left, so higher y is higher on screen. Lines within
        /// 1% of the height count as one row, read left to right.
        static func readingOrder(_ a: Line, _ b: Line) -> Bool {
            let dy = a.box.origin.y - b.box.origin.y
            if abs(dy) > 0.01 { return dy > 0 }
            return a.box.origin.x < b.box.origin.x
        }
    }
}
