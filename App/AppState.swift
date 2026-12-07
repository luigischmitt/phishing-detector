import Detection
import Foundation
import Observation

/// Whether the user has paused monitoring.
enum MonitoringStatus: Equatable {
    case active
    /// Paused until `until`, or until the app restarts when `nil`.
    case paused(until: Date?)

    var isPaused: Bool { self != .active }
}

@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    let permissions = PermissionsModel()
    let urlMonitor = BrowserURLMonitor()
    let emailMonitor = EmailMonitor()
    let ocrMonitor = OCRMonitor()
    let mascot = MascotController()
    let history = HistoryStore()
    private(set) var status: MonitoringStatus = .active
    private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var onboarding = OnboardingWindow(permissions: permissions)
    @ObservationIgnored private lazy var historyWindow = HistoryWindow(state: self)

    /// The fish sleeps, and nothing is watched, when paused or missing permissions.
    var isSleeping: Bool { status.isPaused || !permissions.snapshot.isReady }

    private init() {
        permissions.onChange = { [weak self] in self?.updateMonitoring() }
        updateMonitoring()
        Task { [weak self, urlMonitor] in
            for await event in urlMonitor.events {
                self?.handle(event)
            }
        }
        Task { [weak self, emailMonitor] in
            for await event in emailMonitor.events {
                self?.handle(event)
            }
        }
        Task { [weak self, ocrMonitor] in
            for await event in ocrMonitor.events {
                self?.handle(event)
            }
        }
    }

    /// Text read by OCR goes through the same email heuristics (links, sender, scam words).
    /// Like the email reader, words alone don't wake the fish.
    private func handle(_ event: OCREvent) {
        let result = EmailEngine.default.assess(event.message)
        #if DEBUG
        print("[ocr]     \(event.appName): \(event.lines) lines, capture \(event.captureTime), OCR \(event.ocrTime)")
        print("[risk]    \(result.risk.verdict()) score=\(result.risk.score) textOnly=\(result.isTextOnly) \(result.risk.reasons.map(\.message))")
        #endif
        guard !result.isTextOnly else { return }
        if let site = result.suspectDomain, history.isAllowed(site) { return }
        let fingerprint = String(event.message.body.prefix(400).hashValue, radix: 36)
        guard let alert = MascotAlert(email: result, client: .screen, fingerprint: fingerprint) else { return }
        present(alert, remember: true)
    }

    /// The pipeline for an email on screen: email heuristics, allowlist, then the fish.
    /// Words alone don't wake the fish here (the screen may be an inbox list): those
    /// cases wait for the on-device model.
    private func handle(_ event: EmailEvent) {
        let result = EmailEngine.default.assess(event.message)
        #if DEBUG
        print("[email]   \(event.client.displayName): \(event.message.body.count) chars, \(event.message.links.count) links, read in \(event.readTime)")
        print("[risk]    \(result.risk.verdict()) score=\(result.risk.score) textOnly=\(result.isTextOnly) unsure=\(result.needsSecondOpinion) \(result.risk.reasons.map(\.message))")
        #endif
        guard !result.isTextOnly else { return }
        if let site = result.suspectDomain, history.isAllowed(site) { return }
        let fingerprint = String(event.message.body.prefix(400).hashValue, radix: 36)
        guard let alert = MascotAlert(email: result, client: event.client, fingerprint: fingerprint) else { return }
        present(alert, remember: true)
    }

    /// The detection pipeline for one URL: allowlist, then heuristics, then the fish.
    private func handle(_ event: BrowserURLEvent) {
        #if DEBUG
        print("[monitor] \(event.browser.displayName)\(event.isPrivate ? " (private)" : ""): \(event.url.absoluteString)")
        #endif
        if let site = HeuristicEngine.default.siteKey(for: event.url), history.isAllowed(site) {
            #if DEBUG
            print("[risk]    allowed by the user: \(site)")
            #endif
            return
        }
        let risk = assess(url: event.url)
        #if DEBUG
        print("[risk]    \(risk.verdict()) score=\(risk.score) \(risk.reasons.map(\.message))")
        #endif
        guard let alert = MascotAlert(url: event.url, assessment: risk) else { return }
        present(alert, remember: !event.isPrivate)
    }

    /// Shows the fish and, unless the tab is private, keeps the alert in the history.
    private func present(_ alert: MascotAlert, remember: Bool) {
        var record: AlertRecord?
        let shown = mascot.show(alert) { [weak self] action in
            guard let self else { return }
            if action == .markedSafe { self.history.allow(alert.site) }
            if let record { self.history.setAction(action, for: record) }
        }
        guard shown, remember else { return }
        record = history.record(alert)
    }

    // The History window reads the store through @Query, so it refreshes on its own.
    func allowAgain(_ site: String) { history.allow(site) }
    func removeFromAllowlist(_ site: String) { history.disallow(site) }
    func clearHistory() { history.clearHistory() }

    func showHistory() {
        historyWindow.show()
    }

    /// Watches the browser only while the fish is awake.
    private func updateMonitoring() {
        urlMonitor.setEnabled(!isSleeping)
        emailMonitor.setEnabled(!isSleeping)
        ocrMonitor.setEnabled(!isSleeping)
    }

    /// Shows the fish with a made-up phishing page, to see what an alert looks like.
    func showTestAlert() {
        let url = URL(string: "https://itau.com.br.verifica.ru/login")!
        if let alert = MascotAlert(url: url, assessment: assess(url: url)) {
            // Not kept in the history, so it stays about real alerts; "This is safe" here is a no-op too.
            mascot.show(alert, force: true)
        }
    }

    func showPermissions() {
        onboarding.show()
    }

    /// Pauses monitoring for `duration` seconds, or until restart when `nil`.
    func pause(for duration: TimeInterval?) {
        resumeTask?.cancel()
        resumeTask = nil
        guard let duration else {
            status = .paused(until: nil)
            updateMonitoring()
            return
        }
        status = .paused(until: Date().addingTimeInterval(duration))
        updateMonitoring()
        resumeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.resume()
        }
    }

    func resume() {
        resumeTask?.cancel()
        resumeTask = nil
        status = .active
        updateMonitoring()
    }
}
