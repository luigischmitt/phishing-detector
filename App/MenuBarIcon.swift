import AppKit
import SwiftUI

/// Menu bar icon: the fish, with a small "zZ" at its top-right corner while paused.
enum MenuBarIcon {
    static func image(paused: Bool) -> Image {
        paused ? Image(nsImage: sleepingFish) : Image(systemName: "fish")
    }

    /// A template image, so macOS tints it for light/dark menu bars.
    private static let sleepingFish: NSImage = {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let fish = NSImage(systemSymbolName: "fish", accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return NSImage() }

        let zzz = NSAttributedString(
            string: "zZ",
            attributes: [.font: NSFont.systemFont(ofSize: 7, weight: .bold)]
        )
        let zSize = zzz.size()
        let overhang: CGFloat = 3 // how far "zZ" sticks out past the fish's right edge
        let size = NSSize(width: fish.size.width + overhang, height: fish.size.height + 2)

        let image = NSImage(size: size, flipped: false) { _ in
            fish.draw(in: NSRect(origin: .zero, size: fish.size))
            zzz.draw(at: NSPoint(x: size.width - zSize.width, y: size.height - zSize.height))
            return true
        }
        image.isTemplate = true
        return image
    }()
}
