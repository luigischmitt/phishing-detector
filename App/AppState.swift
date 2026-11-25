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
    let mascot = MascotController()
    private(set) var status: MonitoringStatus = .active
    private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var onboarding = OnboardingWindow(permissions: permissions)

    /// The fish sleeps, and nothing is watched, when paused or missing permissions.
    var isSleeping: Bool { status.isPaused || !permissions.snapshot.isReady }

    private init() {
        permissions.onChange = { [weak self] in self?.updateMonitoring() }
        updateMonitoring()
        // The detection pipeline will consume these; for now, debug builds just print them with their risk.
        Task { [urlMonitor, mascot] in
            for await event in urlMonitor.events {
                let risk = assess(url: event.url)
                if let alert = MascotAlert(url: event.url, assessment: risk) { mascot.show(alert) }
                #if DEBUG
                print("[monitor] \(event.browser.displayName)\(event.isPrivate ? " (private)" : ""): \(event.url.absoluteString)")
                print("[risk]    \(risk.verdict()) score=\(risk.score) \(risk.reasons.map(\.message))")
                #endif
            }
        }
    }

    /// Watches the browser only while the fish is awake.
    private func updateMonitoring() {
        urlMonitor.setEnabled(!isSleeping)
    }

    /// Shows the fish with a made-up phishing page, to see what an alert looks like.
    func showTestAlert() {
        let url = URL(string: "https://itau.com.br.verifica.ru/login")!
        if let alert = MascotAlert(url: url, assessment: assess(url: url)) {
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
