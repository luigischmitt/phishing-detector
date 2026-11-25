import Foundation

/// Helpers to spot text that merely *looks* like something else.
enum Lookalikes {
    /// Cyrillic and Greek letters that are visually Latin ones.
    private static let confusables: [Character: Character] = [
        "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "х": "x", "у": "y", "і": "i", "ј": "j",
        "ѕ": "s", "һ": "h", "ԁ": "d", "ӏ": "l", "ԛ": "q", "ԝ": "w", "ɡ": "g", "ℓ": "l",
        "ο": "o", "α": "a", "ν": "v", "ρ": "p", "ι": "i", "κ": "k", "τ": "t",
    ]

    enum Script { case latin, cyrillic, greek, other }

    static func script(of scalar: Unicode.Scalar) -> Script {
        switch scalar.value {
        case 0x30...0x39, 0x2D: .other // digits and hyphen belong to every script
        case 0x61...0x7A, 0xC0...0x24F: .latin
        case 0x400...0x52F: .cyrillic
        case 0x370...0x3FF: .greek
        default: .other
        }
    }

    /// True if one label mixes Latin letters with Cyrillic or Greek ones.
    static func mixesScripts(_ label: String) -> Bool {
        var hasLatin = false, hasOther = false
        for scalar in label.unicodeScalars {
            switch script(of: scalar) {
            case .latin: hasLatin = true
            case .cyrillic, .greek: hasOther = true
            case .other: break
            }
        }
        return hasLatin && hasOther
    }

    /// Reduces a label to the plain letters a reader would see: strips accents, maps
    /// confusable letters and common substitutions (`0`→`o`, `1`→`l`, `rn`→`m`, `vv`→`w`).
    static func skeleton(_ label: String) -> String {
        let stripped = label.decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { $0.properties.generalCategory != .nonspacingMark }
        var text = String(String.UnicodeScalarView(stripped))
        text = String(text.map { confusables[$0] ?? $0 })
        text = text.replacingOccurrences(of: "rn", with: "m")
            .replacingOccurrences(of: "vv", with: "w")
        return String(text.map { ch -> Character in
            switch ch {
            case "0": "o"
            case "1": "l"
            default: ch
            }
        })
    }

    /// Edit distance between two strings.
    static func levenshtein(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return previous[b.count]
    }
}
