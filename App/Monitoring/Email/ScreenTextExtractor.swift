import Foundation

/// The little a text extractor needs from an accessibility element. `AXElementNode`
/// wraps the real thing; tests use a plain struct.
protocol TextTreeNode {
    var role: String { get }
    var value: String? { get }
    var title: String? { get }
    var url: URL? { get }
    var children: [Self] { get }
}

/// What could be read from a window: its text, in reading order, and its links.
struct ScreenText: Equatable, Sendable {
    var text: String
    var links: [(url: URL, text: String?)]
    /// A limit cut the walk short.
    var isTruncated: Bool

    static func == (lhs: ScreenText, rhs: ScreenText) -> Bool {
        lhs.text == rhs.text && lhs.isTruncated == rhs.isTruncated
            && lhs.links.map(\.url) == rhs.links.map(\.url) && lhs.links.map(\.text) == rhs.links.map(\.text)
    }
}

/// Walks an accessibility tree and keeps what a person reads: static text and links.
///
/// Controls (buttons, menus, toolbars) are skipped, and so are native lists and tables
/// outside web content: in Mail those are the mailbox sidebar and the message list,
/// which hold other emails' subjects. Bounded in nodes, depth and characters so a huge
/// page can't stall it.
struct ScreenTextExtractor {
    var maxNodes = 5_000
    var maxDepth = 80
    var maxCharacters = 20_000

    static let skippedRoles: Set<String> = [
        "AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXToolbar",
        "AXMenuBar", "AXMenu", "AXMenuItem", "AXScrollBar", "AXSlider", "AXImage", "AXTabGroup",
        "AXComboBox", "AXTextField", "AXSearchField", "AXDisclosureTriangle", "AXSplitter",
    ]
    /// Skipped only outside web content: inside a web page, tables are often just layout.
    static let nativeListRoles: Set<String> = ["AXTable", "AXOutline", "AXList", "AXBrowser"]

    func extract<Node: TextTreeNode>(from root: Node) -> ScreenText {
        var walk = Walk(limits: self)
        walk.visit(root, depth: 0, inWeb: false)
        return ScreenText(text: walk.chunks.joined(separator: " "), links: walk.links, isTruncated: walk.isTruncated)
    }

    private struct Walk {
        let limits: ScreenTextExtractor
        var chunks: [String] = []
        var links: [(url: URL, text: String?)] = []
        var characters = 0
        var nodes = 0
        var isTruncated = false

        init(limits: ScreenTextExtractor) {
            self.limits = limits
        }

        private var isFull: Bool { characters >= limits.maxCharacters || nodes >= limits.maxNodes }

        mutating func visit<Node: TextTreeNode>(_ node: Node, depth: Int, inWeb: Bool) {
            guard !isFull, depth <= limits.maxDepth else {
                isTruncated = true
                return
            }
            nodes += 1
            let role = node.role
            if ScreenTextExtractor.skippedRoles.contains(role) { return }
            if !inWeb, ScreenTextExtractor.nativeListRoles.contains(role) { return }

            switch role {
            case "AXStaticText", "AXTextArea":
                add(node.value ?? node.title)
            case "AXLink":
                var label = Walk(limits: limits)
                for child in node.children { label.visit(child, depth: depth + 1, inWeb: true) }
                nodes += label.nodes
                let text = label.chunks.joined(separator: " ")
                let shown = text.isEmpty ? (node.title ?? node.value) : text
                add(shown)
                if let url = node.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    links.append((url, shown?.isEmpty == false ? shown : nil))
                }
            default:
                let web = inWeb || role == "AXWebArea"
                for child in node.children {
                    visit(child, depth: depth + 1, inWeb: web)
                    if isFull { isTruncated = true; break }
                }
            }
        }

        private mutating func add(_ text: String?) {
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
            let room = limits.maxCharacters - characters
            guard room > 0 else { isTruncated = true; return }
            let piece = text.count > room ? String(text.prefix(room)) : text
            if piece.count < text.count { isTruncated = true }
            chunks.append(piece)
            characters += piece.count
        }
    }
}
