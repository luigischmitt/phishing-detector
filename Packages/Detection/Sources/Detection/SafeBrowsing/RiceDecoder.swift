import Foundation

/// Golomb-Rice decoding of Safe Browsing v5 `RiceDeltaEncoded32Bit` (hash prefixes and
/// removal indices). See https://developers.google.com/safe-browsing/reference/Local.Database.
public enum RiceDecoder {
    public enum Failure: Error, Equatable {
        case badParameter
        case truncated
    }

    /// `firstValue`, then `entriesCount` deltas from `encoded`, read as a little-endian bit
    /// stream (least significant bit of each byte first): a unary quotient (1s ended by a 0)
    /// and a `riceParameter`-bit remainder.
    public static func decode(firstValue: UInt32, riceParameter: Int, entriesCount: Int, encoded: Data) throws -> [UInt32] {
        var values = [firstValue]
        guard entriesCount > 0 else { return values }
        guard (1...32).contains(riceParameter) else { throw Failure.badParameter }
        values.reserveCapacity(entriesCount + 1)

        let bytes = [UInt8](encoded)
        var bit = 0
        let totalBits = bytes.count * 8
        func readBit() throws -> UInt64 {
            guard bit < totalBits else { throw Failure.truncated }
            let value = UInt64((bytes[bit >> 3] >> UInt8(bit & 7)) & 1)
            bit += 1
            return value
        }

        var current = UInt64(firstValue)
        for _ in 0..<entriesCount {
            var quotient: UInt64 = 0
            while try readBit() == 1 { quotient += 1 }
            var remainder: UInt64 = 0
            for i in 0..<riceParameter { remainder |= try readBit() << UInt64(i) }
            current += (quotient << UInt64(riceParameter)) | remainder
            guard current <= UInt64(UInt32.max) else { throw Failure.truncated }
            values.append(UInt32(current))
        }
        return values
    }
}
