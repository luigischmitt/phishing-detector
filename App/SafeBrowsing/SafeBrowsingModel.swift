import Detection
import Foundation
import Observation
import OSLog

/// The opt-in Google Safe Browsing layer. Off by default; with it off the app never
/// contacts Google. Turning it on needs the user's own API key.
@MainActor
@Observable
final class SafeBrowsingModel {
    private(set) var settings: SafeBrowsingClient.Settings
    private(set) var lastError: String?

    @ObservationIgnored let client: SafeBrowsingClient
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private let persist: Bool

    private static let enabledKey = "safeBrowsingEnabled"
    private static let log = Logger(subsystem: "dev.luigischmitt.PhishingDetector", category: "safebrowsing")

    /// `persist: false` and an injected client are for tests: no Keychain, no network.
    init(client: SafeBrowsingClient? = nil, settings: SafeBrowsingClient.Settings? = nil, persist: Bool = true) {
        let initial = settings ?? (persist && !FeedScheduler.isRunningTests
            ? SafeBrowsingClient.Settings(isEnabled: UserDefaults.standard.bool(forKey: Self.enabledKey), apiKey: KeychainStore.read())
            : SafeBrowsingClient.Settings())
        self.settings = initial
        self.persist = persist && !FeedScheduler.isRunningTests
        self.client = client ?? SafeBrowsingClient(settings: initial, http: URLSession(configuration: .ephemeral))
        startRefreshing()
    }

    func apply(_ new: SafeBrowsingClient.Settings) {
        settings = new
        if persist {
            UserDefaults.standard.set(new.isEnabled, forKey: Self.enabledKey)
            KeychainStore.write(new.apiKey)
        }
        Task { await client.update(settings: new) }
        startRefreshing()
    }

    /// Asks only when on; the client itself sends nothing but 4-byte hash prefixes.
    func check(_ url: URL) async -> SafeBrowsingClient.Verdict {
        guard settings.isActive else { return .notFlagged }
        return await client.check(url)
    }

    /// Keeps the local prefix list fresh while active (the server sets the pace; ~30 min).
    private func startRefreshing() {
        refreshTask?.cancel()
        guard settings.isActive, !FeedScheduler.isRunningTests else { return }
        refreshTask = Task { [weak self, client] in
            while !Task.isCancelled {
                do {
                    try await client.refreshList()
                    self?.lastError = nil
                } catch {
                    self?.lastError = String(localized: "Couldn't update the Safe Browsing list. Check your API key.")
                    Self.log.notice("Safe Browsing list update failed: \(String(describing: type(of: error)), privacy: .public)")
                }
                try? await Task.sleep(for: .seconds(15 * 60))
            }
        }
    }
}
