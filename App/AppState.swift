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
    private(set) var status: MonitoringStatus = .active
    private var resumeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var onboarding = OnboardingWindow(permissions: permissions)

    /// The fish sleeps, and nothing is watched, when paused or missing permissions.
    var isSleeping: Bool { status.isPaused || !permissions.snapshot.isReady }

    func showPermissions() {
        onboarding.show()
    }

    /// Pauses monitoring for `duration` seconds, or until restart when `nil`.
    func pause(for duration: TimeInterval?) {
        resumeTask?.cancel()
        resumeTask = nil
        guard let duration else {
            status = .paused(until: nil)
            return
        }
        status = .paused(until: Date().addingTimeInterval(duration))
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
    }
}
