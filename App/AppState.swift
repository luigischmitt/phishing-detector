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
    let judge = JudgeQueue()
    let mascot = MascotController()
    let history = HistoryStore()
    let feeds = FeedScheduler()
    let safeBrowsing = SafeBrowsingModel()
    private(set) var status: MonitoringStatus = .active
    private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var onboarding = OnboardingWindow(permissions: permissions)
    @ObservationIgnored private lazy var historyWindow = HistoryWindow(state: self)
    @ObservationIgnored private lazy var safeBrowsingWindow = SafeBrowsingWindow(model: safeBrowsing)

    /// The fish sleeps, and nothing is watched, when paused or missing permissions.
    var isSleeping: Bool { status.isPaused || !permissions.snapshot.isReady }

    private init() {
        permissions.onChange = { [weak self] in self?.updateMonitoring() }
        updateMonitoring()
        // Lists update even while the fish sleeps: they're ready the moment it wakes.
        feeds.start()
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

    /// Text read by OCR goes through the same pipeline as emails.
    private func handle(_ event: OCREvent) {
        #if DEBUG
        print("[ocr]     \(event.appName): \(event.lines) lines, capture \(event.captureTime), OCR \(event.ocrTime)")
        #endif
        judgeText(event.message, client: .screen)
    }

    private func handle(_ event: EmailEvent) {
        #if DEBUG
        print("[email]   \(event.client.displayName): \(event.message.body.count) chars, \(event.message.links.count) links, read in \(event.readTime)")
        #endif
        judgeText(event.message, client: event.client)
    }

    /// Layers 3 and 5 for text: heuristics settle clear cases at once; gray ones go to the
    /// on-device model, when there is one. Without it, words alone never wake the fish.
    private func judgeText(_ message: EmailMessage, client: EmailClient) {
        // Links on a public phishing list count as evidence, like pages do.
        let result = EmailEngine(blocklist: feeds.currentIndex()).assess(message)
        #if DEBUG
        print("[risk]    \(result.risk.verdict()) score=\(result.risk.score) textOnly=\(result.isTextOnly) unsure=\(result.needsSecondOpinion) \(result.risk.reasons.map(\.message))")
        #endif
        if let site = result.suspectDomain, history.isAllowed(site) { return }
        let fingerprint = String(message.body.prefix(400).hashValue, radix: 36)

        guard result.needsSecondOpinion, judge.isAvailable else {
            let decision = SecondOpinion.decide(result, model: nil)
            if let alert = MascotAlert(email: result, decision: decision, client: client, fingerprint: fingerprint) {
                present(alert, remember: true)
            }
            return
        }
        judge.ask(ModelPrompt.excerpt(of: message, heuristics: result)) { [weak self] opinion, timing in
            let decision = SecondOpinion.decide(result, model: opinion)
            #if DEBUG
            print("[model]   \(opinion.map { "\($0.verdict) \"\($0.reason)\"" } ?? "no answer") in \(timing.elapsed)\(timing.timedOut ? " (timed out)" : "")")
            #endif
            guard let self, let alert = MascotAlert(email: result, decision: decision, client: client, fingerprint: fingerprint) else { return }
            self.present(alert, remember: true)
        }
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
        // The allowlist above already won; the blocklist joins the heuristics here.
        let risk = HeuristicEngine.default.assess(url: event.url, blocklist: feeds.currentIndex())
        #if DEBUG
        print("[risk]    \(risk.verdict()) score=\(risk.score) \(risk.reasons.map(\.message))")
        #endif
        if let alert = MascotAlert(url: event.url, assessment: risk) {
            present(alert, remember: !event.isPrivate)
            return
        }
        // Local layers found nothing. If the user opted in, ask Safe Browsing (prefixes only).
        guard safeBrowsing.settings.isActive else { return }
        Task { [weak self] in
            guard let self, case .flagged = await self.safeBrowsing.check(event.url) else { return }
            let flagged = SafeBrowsingVerdict.assessment(adding: risk, url: event.url)
            if let alert = MascotAlert(url: event.url, assessment: flagged) { self.present(alert, remember: !event.isPrivate) }
        }
    }

    /// Shows the fish and, unless the tab is private, keeps the alert in the history.
    private func present(_ alert: MascotAlert, remember: Bool) {
        var record: AlertRecord?
        let shown = mascot.show(alert) { [weak self] action in
            guard let self else { return }
            if action == .markedSafe, alert.canTrust { self.history.allow(alert.site) }
            if let record { self.history.setAction(action, for: record) }
        }
        guard shown, remember else { return }
        record = history.record(alert)
    }

    // The History window reads the store through @Query, so it refreshes on its own.
    func allowAgain(_ site: String) {
        guard !site.isEmpty else { return }
        history.allow(site)
    }
    func removeFromAllowlist(_ site: String) { history.disallow(site) }
    func clearHistory() { history.clearHistory() }

    func showSafeBrowsing() {
        safeBrowsingWindow.show()
    }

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
