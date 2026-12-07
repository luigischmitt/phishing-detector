import Foundation
import Testing
@testable import Detection

/// Examples from https://developers.google.com/safe-browsing/v4/urls-hashing.
@Suite("Safe Browsing expressions")
struct SafeBrowsingExpressionTests {
    @Test func docsExampleWithQuery() {
        #expect(Set(SafeBrowsingExpressions.expressions(for: "http://a.b.c/1/2.html?param=1")) == [
            "a.b.c/1/2.html?param=1", "a.b.c/1/2.html", "a.b.c/", "a.b.c/1/",
            "b.c/1/2.html?param=1", "b.c/1/2.html", "b.c/", "b.c/1/",
        ])
    }

    @Test func docsExampleWithManyLabels() {
        #expect(Set(SafeBrowsingExpressions.expressions(for: "http://a.b.c.d.e.f.g/1.html")) == [
            "a.b.c.d.e.f.g/1.html", "a.b.c.d.e.f.g/", "c.d.e.f.g/1.html", "c.d.e.f.g/",
            "d.e.f.g/1.html", "d.e.f.g/", "e.f.g/1.html", "e.f.g/", "f.g/1.html", "f.g/",
        ])
    }

    @Test func docsExampleIPAddress() {
        #expect(Set(SafeBrowsingExpressions.expressions(for: "http://1.2.3.4/1/")) == ["1.2.3.4/1/", "1.2.3.4/"])
    }

    @Test func canonicalization() {
        func c(_ s: String) -> String? {
            SafeBrowsingExpressions.canonicalize(s).map { $0.host + $0.path + ($0.query.map { "?" + $0 } ?? "") }
        }
        #expect(c("http://host/%25%32%35") == "host/%25")
        #expect(c("http://www.GOOgle.com/") == "www.google.com/")
        #expect(c("http://www.google.com...") == "www.google.com/")
        #expect(c("http://www.google.com/blah/..") == "www.google.com/")
        #expect(c("http://www.google.com/foo//bar") == "www.google.com/foo/bar")
        #expect(c("http://www.google.com/q?r?s") == "www.google.com/q?r?s")
        #expect(c("http://www.google.com/#frag") == "www.google.com/")
        #expect(c("http://3279880203/blah") == "195.127.0.11/blah")
        #expect(c("http://www.evil.com/blah#frag") == "www.evil.com/blah")
        #expect(c("http://www.google.com") == "www.google.com/")
        #expect(c("ftp://x.com/") == nil)
    }

    @Test func atMostThirtyAndPrefixesAreBigEndian() {
        let many = SafeBrowsingExpressions.expressions(for: "https://a.b.c.d.e.f/1/2/3/4/5/6.html?q=1")
        #expect(many.count <= 30)
        let first = SafeBrowsingExpressions.hashPrefixes(for: "http://a.b.c/")[0]
        #expect(first.expression == "a.b.c/")
        #expect(first.fullHash.count == 32)
        #expect(first.prefix == first.fullHash.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
    }
}
