import SwiftUI

struct OnboardingView: View {
    let permissions: PermissionsModel
    let onClose: () -> Void

    private var snapshot: PermissionSnapshot { permissions.snapshot }

    var body: some View {
        VStack(spacing: 18) {
            Image("Fish")
                .resizable()
                .scaledToFit()
                .frame(height: 90)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(snapshot.isReady ? "All set. I've got you!" : "Let me watch your back")
                    .font(.title2.bold())
                Text("I check the sites you open and warn you about fakes. Everything stays on your Mac.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                accessibilityRow
                ForEach(snapshot.installedBrowsers, id: \.self) { browserRow($0) }
            }

            Text("One browser is enough.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            screenRecordingRow

            Button(snapshot.isReady ? "Done" : "Later") { onClose() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(28)
        .frame(width: 440)
    }

    // MARK: - Rows

    private var accessibilityRow: some View {
        PermissionRow(
            title: String(localized: "Accessibility"),
            detail: "So I notice when you switch tabs.",
            granted: snapshot.accessibilityGranted
        ) {
            Button("Open Settings") { permissions.requestAccessibility() }
        }
    }

    /// Optional, so it sits below the required ones and never blocks "Done".
    private var screenRecordingRow: some View {
        PermissionRow(
            title: String(localized: "Screen Recording (optional)"),
            detail: "So I can read PDFs and images too. macOS asks again now and then; that's normal.",
            granted: snapshot.screenRecordingGranted
        ) {
            Button("Turn on") { permissions.requestScreenRecording() }
        }
    }

    private func browserRow(_ browser: Browser) -> some View {
        let state = snapshot.automation(for: browser)
        return PermissionRow(
            title: browser.displayName,
            detail: detail(for: state),
            granted: state == .granted
        ) {
            switch state {
            case .denied:
                Button("Open Settings") { permissions.openAutomationSettings() }
            default:
                Button(state == .notRunning ? "Open & allow" : "Allow") {
                    Task { await permissions.requestAutomation(for: browser) }
                }
            }
        }
    }

    private func detail(for state: BrowserAutomation) -> LocalizedStringKey {
        switch state {
        case .denied: "Denied. Turn it on in System Settings."
        case .notRunning: "I'll open it to ask."
        default: "So I can read the active tab's address."
        }
    }
}

private struct PermissionRow<Action: View>: View {
    let title: String
    let detail: LocalizedStringKey
    let granted: Bool
    @ViewBuilder let action: Action

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(granted ? Color.green : Color.secondary)
                .accessibilityLabel(granted ? "Granted" : "Pending")
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !granted { action }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}
