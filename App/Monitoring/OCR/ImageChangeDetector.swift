import CoreGraphics

/// Tells whether a window looks different from the last time, cheaply, so OCR only runs
/// when something changed.
///
/// Shrinks the image to a 16×16 grayscale thumbnail and keeps one bit per pixel (brighter
/// than the average or not). Scrolling or a new page flips many bits; a blinking cursor or
/// a clock flips a few.
struct ImageChangeDetector {
    /// Bits (out of 256) that may differ before it counts as a change.
    var tolerance = 6
    private var last: Fingerprint?

    struct Fingerprint: Equatable {
        let bits: [UInt64] // 4 × 64 = 256

        func distance(to other: Fingerprint) -> Int {
            zip(bits, other.bits).reduce(0) { $0 + ($1.0 ^ $1.1).nonzeroBitCount }
        }
    }

    static let side = 16

    /// Records `image` and returns whether it differs from the previous one. The first image always counts.
    mutating func hasChanged(_ image: CGImage) -> Bool {
        guard let print = Self.fingerprint(of: image) else { return true }
        defer { last = print }
        guard let last else { return true }
        return print.distance(to: last) > tolerance
    }

    mutating func reset() {
        last = nil
    }

    static func fingerprint(of image: CGImage) -> Fingerprint? {
        let side = Self.side
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        let average = pixels.reduce(0) { $0 + Int($1) } / pixels.count
        var bits = [UInt64](repeating: 0, count: pixels.count / 64)
        for (i, value) in pixels.enumerated() where Int(value) > average {
            bits[i / 64] |= 1 << UInt64(i % 64)
        }
        return Fingerprint(bits: bits)
    }
}
