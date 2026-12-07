import ApplicationServices
import Foundation

/// A live accessibility element as a `TextTreeNode`. Each property is one IPC round
/// trip to the target app, so the extractor's limits matter.
struct AXElementNode: TextTreeNode {
    let element: AXUIElement

    var role: String { string("AXRole") ?? "" }
    var value: String? { string("AXValue") }
    var title: String? { string("AXTitle") ?? string("AXDescription") }

    var url: URL? {
        guard let raw = attribute("AXURL") else { return nil }
        if CFGetTypeID(raw) == CFURLGetTypeID() { return (raw as! CFURL) as URL } // checked by the type ID
        return (raw as? String).flatMap(URL.init(string:))
    }

    var children: [AXElementNode] {
        guard let raw = attribute("AXChildren"), let array = raw as? [AXUIElement] else { return [] }
        return array.map(AXElementNode.init)
    }

    /// The app's focused window.
    static func focusedWindow(pid: pid_t) -> AXElementNode? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5) // a hung app must not hang us
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXFocusedWindow" as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return AXElementNode(element: value as! AXUIElement) // checked by the type ID above
    }

    /// Chrome (and other Chromium browsers) keep web pages out of the accessibility tree
    /// until an assistive app asks, so Gmail would read as just tabs and toolbar. Setting
    /// `AXManualAccessibility` turns the page tree on, like VoiceOver does. Safari ignores it.
    @discardableResult
    static func enableWebAccessibility(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue) == .success
    }

    private func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private func string(_ name: String) -> String? {
        attribute(name) as? String
    }
}
