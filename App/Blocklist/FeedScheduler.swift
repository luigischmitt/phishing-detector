import Detection
import Foundation
import Observation
import OSLog

/// Keeps the local phishing lists fresh: once shortly after launch, then about every 6 hours
/// with `NSBackgroundActivityScheduler`, which lets macOS pick a moment when the Mac is idle
/// and on power. Only the lists are downloaded; nothing about the user is sent.
@MainActor
@Observable
final class FeedScheduler {
    /// For the menu: when any list last got new content.
    private(set) var lastUpdated: Date?
    private(set) var isUpdating = false
    /// Called after an update brought new content, so the lookup index can reload.
    @ObservationIgnored var onUpdate: (() -> Void)?

    @ObservationIgnored let updater: FeedUpdater
    @ObservationIgnored private var activity: NSBackgroundActivityScheduler?
    /// Built on first use and after each update with new content; `nil` until then.
    @ObservationIgnored private(set) var index: BlocklistIndex?
    @ObservationIgnored private var isBuilding = false

    private static let log = Logger(subsystem: "dev.luigischmitt.PhishingDetector", category: "feeds")

    static var defaultFolder: URL {
        URL.applicationSupportDirectory.appending(path: "PhishingDetector/Blocklists", directoryHint: .isDirectory)
    }

    /// Test runs host the app; they must never reach the network.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    init(updater: FeedUpdater = FeedUpdater(folder: FeedScheduler.defaultFolder, http: FeedScheduler.session)) {
        self.updater = updater
        Task { self.lastUpdated = await updater.lastUpdated }
    }

    /// An ephemeral session: no cookies, no cache on disk, no credentials.
    private static var session: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    func start() {
        guard activity == nil, !Self.isRunningTests else { return }
        let activity = NSBackgroundActivityScheduler(identifier: "dev.luigischmitt.PhishingDetector.feeds")
        activity.repeats = true
        activity.interval = 6 * 3600
        activity.tolerance = 3600
        activity.qualityOfService = .utility
        activity.schedule { [weak self] completion in
            Task { @MainActor in
                await self?.update()
                completion(.finished)
            }
        }
        self.activity = activity
        // First run: don't wait 6 hours. The updater skips feeds checked recently.
        Task { await update() }
    }

    func stop() {
        activity?.invalidate()
        activity = nil
    }

    /// Updates the feeds that are due; `force` ignores the per-feed minimum interval (menu action).
    func update(force: Bool = false) async {
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        let outcomes = await updater.updateAll(force: force)
        for (id, outcome) in outcomes {
            switch outcome {
            case .failed(let reason): Self.log.notice("Feed \(id, privacy: .public) kept its last copy: \(reason, privacy: .public)")
            case .updated(let entries): Self.log.info("Feed \(id, privacy: .public) updated: \(entries) entries")
            case .notModified, .skippedTooSoon: break
            }
        }
        lastUpdated = await updater.lastUpdated
        if outcomes.values.contains(where: { if case .updated = $0 { true } else { false } }) {
            await reloadIndex()
            onUpdate?()
        }
    }

    /// The index if it's ready; otherwise starts building it and answers `nil` this time.
    /// Lookups never wait on the disk.
    func currentIndex() -> BlocklistIndex? {
        if index == nil, !isBuilding { Task { await reloadIndex() } }
        return index
    }

    /// Reads the local copies (off the main actor, in the updater) and swaps the index in.
    func reloadIndex() async {
        guard !isBuilding else { return }
        isBuilding = true
        defer { isBuilding = false }
        let fresh = await updater.buildIndex()
        index = fresh
        Self.log.info("Blocklist index: \(fresh.urlCount) URLs, \(fresh.domainCount) domains, ~\(fresh.estimatedBytes / 1_048_576) MB")
    }
}
