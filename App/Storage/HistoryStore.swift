import Foundation
import OSLog
import SwiftData

/// The allowlist and alert history, kept on disk with SwiftData. Nothing leaves the Mac.
@MainActor
final class HistoryStore {
    let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    /// Mirrors the `AllowedSite` table: checked on every URL, so it must not hit the disk.
    private var allowed: Set<String> = []

    /// History is capped so the store stays small; the allowlist is not.
    static let maxAlerts = 500

    private static let log = Logger(subsystem: "dev.luigischmitt.PhishingDetector", category: "history")

    /// The app's store, in Application Support. Not sandboxed, so SwiftData's default
    /// location would be a generic `default.store` shared with other apps.
    static var defaultURL: URL {
        let folder = URL.applicationSupportDirectory.appending(path: "PhishingDetector", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "History.store")
    }

    /// Falls back to memory when the file can't be opened, so the fish keeps working.
    convenience init(url: URL = HistoryStore.defaultURL) {
        let schema = Self.schema
        do {
            self.init(container: try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url)))
        } catch {
            Self.log.error("Couldn't open the history store, keeping it in memory: \(error.localizedDescription, privacy: .public)")
            self.init(inMemory: true)
        }
    }

    /// For tests.
    convenience init(inMemory: Bool) {
        let schema = Self.schema
        // swiftlint:disable:next force_try
        self.init(container: try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)))
    }

    private init(container: ModelContainer) {
        self.container = container
        let sites = (try? container.mainContext.fetch(FetchDescriptor<AllowedSite>())) ?? []
        allowed = Set(sites.map(\.site))
    }

    private static let schema = Schema([AlertRecord.self, AllowedSite.self])

    // MARK: - Allowlist

    func isAllowed(_ site: String) -> Bool {
        allowed.contains(site)
    }

    func allow(_ site: String, at date: Date = .now) {
        guard allowed.insert(site).inserted else { return }
        context.insert(AllowedSite(site: site, date: date))
        save()
    }

    func disallow(_ site: String) {
        guard allowed.remove(site) != nil else { return }
        // One by one rather than a batch delete, so @Query views see the change.
        let matches = (try? context.fetch(FetchDescriptor<AllowedSite>(predicate: #Predicate { $0.site == site }))) ?? []
        matches.forEach(context.delete)
        save()
    }

    // MARK: - History

    @discardableResult
    func record(_ alert: MascotAlert, at date: Date = .now) -> AlertRecord {
        let record = AlertRecord(
            date: date, host: alert.host, site: alert.site, score: alert.score,
            verdict: alert.verdict, reasons: alert.reasons
        )
        context.insert(record)
        pruneHistory()
        save()
        return record
    }

    func setAction(_ action: AlertAction, for record: AlertRecord) {
        record.action = action
        save()
    }

    func clearHistory() {
        ((try? context.fetch(FetchDescriptor<AlertRecord>())) ?? []).forEach(context.delete)
        save()
    }

    func recentAlerts(limit: Int = maxAlerts) -> [AlertRecord] {
        var descriptor = FetchDescriptor<AlertRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = limit
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Deletes the oldest records past the cap. (`fetchOffset` alone is ignored without a
    /// `fetchLimit`, so count first and fetch exactly the excess.)
    private func pruneHistory() {
        let excess = ((try? context.fetchCount(FetchDescriptor<AlertRecord>())) ?? 0) - Self.maxAlerts
        guard excess > 0 else { return }
        var oldest = FetchDescriptor<AlertRecord>(sortBy: [SortDescriptor(\.date)])
        oldest.fetchLimit = excess
        for old in (try? context.fetch(oldest)) ?? [] { context.delete(old) }
    }

    private func save() {
        do { try context.save() } catch {
            Self.log.error("Couldn't save the history: \(error.localizedDescription, privacy: .public)")
        }
    }
}
