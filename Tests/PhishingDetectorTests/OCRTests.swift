import AppKit
import CoreGraphics
import Detection
import Foundation
import Testing
@testable import PhishingDetector

/// Draws text into an in-memory image: what a screenshot of a PDF would look like,
/// without capturing the screen (and so without any permission).
enum TestImages {
    static func text(_ lines: [String], width: Int = 1_200, fontSize: CGFloat = 28) -> CGImage {
        let lineHeight = Int(fontSize * 1.6)
        let height = max(lineHeight * (lines.count + 2), 64)
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: fontSize), .foregroundColor: NSColor.black]
        for (i, line) in lines.enumerated() {
            NSAttributedString(string: line, attributes: attributes)
                .draw(at: CGPoint(x: 40, y: height - lineHeight * (i + 1) - 10))
        }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()!
    }

    static func solid(gray: CGFloat, width: Int = 400, height: Int = 300) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        context.setFillColor(gray: gray, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }
}

@Suite("ImageChangeDetector")
struct ImageChangeDetectorTests {
    @Test func firstImageCountsAsChanged() {
        var detector = ImageChangeDetector()
        let changed = detector.hasChanged(TestImages.text(["Hello"]))
        #expect(changed)
    }

    @Test func sameImageIsNotAChange() {
        var detector = ImageChangeDetector()
        let image = TestImages.text(["Seu Pix foi bloqueado", "Acesse o link"])
        _ = detector.hasChanged(image)
        let changed = detector.hasChanged(image)
        #expect(!changed)
    }

    @Test func differentPageIsAChange() {
        var detector = ImageChangeDetector()
        _ = detector.hasChanged(TestImages.text(["Seu Pix foi bloqueado"], fontSize: 60))
        let changed = detector.hasChanged(TestImages.text(["", "", "Relatório trimestral de vendas", "Tabela 1"], fontSize: 60))
        #expect(changed)
    }

    @Test func resetForgetsTheLastImage() {
        var detector = ImageChangeDetector()
        let image = TestImages.solid(gray: 0.5)
        _ = detector.hasChanged(image)
        detector.reset()
        let changed = detector.hasChanged(image)
        #expect(changed)
    }
}

@Suite("OCRPolicy")
struct OCRPolicyTests {
    @Test func runsOnlyWhenThereIsLittleAccessibleText() {
        #expect(OCRPolicy.shouldRun(bundleID: "com.apple.Preview", accessibleCharacters: 0, screenRecordingGranted: true))
        #expect(!OCRPolicy.shouldRun(bundleID: "com.apple.Preview", accessibleCharacters: 500, screenRecordingGranted: true))
    }

    @Test func neverWithoutPermission() {
        #expect(!OCRPolicy.shouldRun(bundleID: "com.apple.Preview", accessibleCharacters: 0, screenRecordingGranted: false))
    }

    @Test func skipsWatchedAndSensitiveApps() {
        for id in ["com.apple.Safari", "com.apple.mail", "dev.luigischmitt.PhishingDetector", "com.apple.Passwords"] {
            #expect(!OCRPolicy.shouldRun(bundleID: id, accessibleCharacters: 0, screenRecordingGranted: true), "\(id)")
        }
        #expect(!OCRPolicy.shouldRun(bundleID: nil, accessibleCharacters: 0, screenRecordingGranted: true))
    }
}

/// Stand-ins for the screen and for Vision.
struct FakeCapturer: WindowCapturing {
    var image: CGImage?
    func captureFrontWindow(of pid: pid_t) async throws -> CGImage? { image }
}

final class CountingRecognizer: TextRecognizing, @unchecked Sendable {
    let lines: [String]
    private(set) var calls = 0
    init(lines: [String]) { self.lines = lines }
    func recognize(_ image: CGImage) async throws -> [String] {
        calls += 1
        return lines
    }
}

@MainActor
@Suite("OCRReader")
struct OCRReaderTests {
    @Test func readsAndSkipsAnUnchangedWindow() async throws {
        let recognizer = CountingRecognizer(lines: ["Seu Pix foi bloqueado", "http://verifica.ru"])
        let reader = OCRReader(capturer: FakeCapturer(image: TestImages.solid(gray: 0.3)), recognizer: recognizer)
        let first = try #require(await reader.read(pid: 1))
        #expect(first.text == "Seu Pix foi bloqueado\nhttp://verifica.ru")
        #expect(first.lines == 2)
        #expect(await reader.read(pid: 1) == nil)
        #expect(recognizer.calls == 1)
    }

    @Test func anotherAppStartsFresh() async {
        let recognizer = CountingRecognizer(lines: ["x"])
        let reader = OCRReader(capturer: FakeCapturer(image: TestImages.solid(gray: 0.3)), recognizer: recognizer)
        _ = await reader.read(pid: 1)
        #expect(await reader.read(pid: 2) != nil)
        #expect(recognizer.calls == 2)
    }

    @Test func nothingCapturedMeansNoOCR() async {
        let recognizer = CountingRecognizer(lines: ["x"])
        let reader = OCRReader(capturer: FakeCapturer(image: nil), recognizer: recognizer)
        #expect(await reader.read(pid: 1) == nil)
        #expect(recognizer.calls == 0)
    }
}

/// Real Vision, on an in-memory image of a phishing PDF. No screen capture involved.
@Suite("VisionTextRecognizer")
struct VisionTextRecognizerTests {
    static let pdfLines = [
        "Banco Itaú - Comunicado urgente",
        "Seu Pix foi bloqueado por atividade suspeita.",
        "Para liberar, confirme seus dados em até 24 horas:",
        "http://itau.com.br.verifica-pix.ru/liberar",
        "Caso contrário sua conta será encerrada.",
    ]

    @Test func accurateReadsAPhishingPDFAndTheFishWouldAlert() async throws {
        let lines = try await timedRecognize(level: .accurate)
        let text = lines.joined(separator: "\n")
        #expect(text.localizedCaseInsensitiveContains("bloqueado"))
        let result = EmailEngine.default.assess(EmailMessage(plainText: text))
        // The link must survive OCR intact: correction is off, so `verifica-pix.ru` stays as is.
        #expect(result.suspectDomain == "verifica-pix.ru", "OCR read: \(lines)")
        #expect(!result.isTextOnly)
        #expect(result.risk.verdict() == .phishing)
    }

    /// `.fast` is recorded for comparison only: it reads `http://` as `http:Il`, which breaks
    /// links, so the app uses `.accurate`.
    @Test func fastIsTimedForComparison() async throws {
        let lines = try await timedRecognize(level: .fast)
        #expect(!lines.isEmpty)
    }

    @Test func theAppUsesAccurate() {
        #expect(VisionTextRecognizer().level == .accurate)
    }

    private func timedRecognize(level: VisionTextRecognizer.Level) async throws -> [String] {
        let image = TestImages.text(Self.pdfLines)
        let clock = ContinuousClock()
        let start = clock.now
        let lines = try await VisionTextRecognizer(level: level).recognize(image)
        print("[ocr] Vision .\(level.rawValue): \(lines.count) lines in \(clock.now - start)")
        return lines
    }
}
