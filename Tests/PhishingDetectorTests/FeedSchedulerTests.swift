import Detection
import Foundation
import Testing
@testable import PhishingDetector

@MainActor
@Suite("FeedScheduler")
struct FeedSchedulerTests {
    /// Answers every feed with a tiny fixture; never touches the network.
    final class FixtureHTTP: HTTPFetching, @unchecked Sendable {
        private let lock = NSLock()
        private(set) var hosts: [String] = []
        func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            lock.withLock { hosts.append(request.url?.host() ?? "") }
            let body = Data("https://a.invalid/x\nb.invalid\n".utf8)
            return (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func testsNeverStartTheRealScheduler() {
        #expect(FeedScheduler.isRunningTests)
    }

    @Test func updateReportsTheDateAndCallsBack() async {
        let folder = URL.temporaryDirectory.appending(path: "sched-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let http = FixtureHTTP()
        let scheduler = FeedScheduler(updater: FeedUpdater(folder: folder, http: http))
        var calledBack = false
        scheduler.onUpdate = { calledBack = true }

        await scheduler.update()
        #expect(scheduler.lastUpdated != nil)
        #expect(calledBack)
        #expect(!scheduler.isUpdating)
        // Only the feeds' own hosts are contacted.
        #expect(Set(http.hosts) == Set(Feed.all.compactMap { $0.url.host() }))
        // An update with new content rebuilds the index.
        let index = try? #require(scheduler.index)
        #expect(index?.lookup(URL(string: "https://www.b.invalid/")!) != nil)
        #expect(index?.lookup(URL(string: "https://a.invalid/x")!)?.matchedOn == .url)
    }

    @Test func indexIsBuiltLazilyFromLocalCopies() async {
        let folder = URL.temporaryDirectory.appending(path: "sched-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let updater = FeedUpdater(folder: folder, http: FixtureHTTP())
        _ = await updater.updateAll()

        let scheduler = FeedScheduler(updater: updater)
        #expect(scheduler.currentIndex() == nil) // not built yet: answer now, build in the background
        await scheduler.reloadIndex()
        #expect(scheduler.currentIndex()?.isEmpty == false)
    }
}
