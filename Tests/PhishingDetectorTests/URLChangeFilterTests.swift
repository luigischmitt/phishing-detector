import Foundation
import Testing
@testable import PhishingDetector

@Suite("URLNormalizer")
struct URLNormalizerTests {
    @Test func keepsHttpAndHttpsUrls() {
        #expect(URLNormalizer.normalize("https://example.com/a?b=1")?.absoluteString == "https://example.com/a?b=1")
        #expect(URLNormalizer.normalize("http://example.com")?.absoluteString == "http://example.com")
    }

    @Test func dropsTheFragment() {
        #expect(URLNormalizer.normalize("https://example.com/page#section")?.absoluteString == "https://example.com/page")
    }

    @Test func ignoresNonWebPages() {
        for raw in ["", "   ", "about:blank", "chrome://settings", "favorites://", "file:///tmp/a.html", "https://", "not a url"] {
            #expect(URLNormalizer.normalize(raw) == nil, "\(raw)")
        }
        #expect(URLNormalizer.normalize(nil) == nil)
    }

    @Test func trimsWhitespace() {
        #expect(URLNormalizer.normalize("  https://example.com/\n")?.host == "example.com")
    }
}

@Suite("URLChangeFilter")
struct URLChangeFilterTests {
    private let a = URL(string: "https://a.example/")!
    private let b = URL(string: "https://b.example/")!

    @Test func firstUrlPasses() {
        var filter = URLChangeFilter()
        let accepted = filter.accept(browser: .safari, url: a)
        #expect(accepted)
    }

    @Test func sameUrlIsSkipped() {
        var filter = URLChangeFilter()
        _ = filter.accept(browser: .safari, url: a)
        let accepted = filter.accept(browser: .safari, url: a)
        #expect(!accepted)
    }

    @Test func newUrlPassesAndComingBackPassesAgain() {
        var filter = URLChangeFilter()
        _ = filter.accept(browser: .safari, url: a)
        let newUrl = filter.accept(browser: .safari, url: b)
        let backToFirst = filter.accept(browser: .safari, url: a)
        #expect(newUrl)
        #expect(backToFirst)
    }

    @Test func sameUrlInAnotherBrowserPasses() {
        var filter = URLChangeFilter()
        _ = filter.accept(browser: .safari, url: a)
        let accepted = filter.accept(browser: .chrome, url: a)
        #expect(accepted)
    }
}
