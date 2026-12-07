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
    }
}
