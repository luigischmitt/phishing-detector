import Detection
import SwiftData
import SwiftUI

/// The last alerts and the sites the user trusts, with a way to stop trusting them.
struct HistoryView: View {
    let state: AppState

    @Query(sort: \AlertRecord.date, order: .reverse) private var alerts: [AlertRecord]
    @Query(sort: \AllowedSite.date, order: .reverse) private var allowed: [AllowedSite]
    @State private var tab = Tab.alerts

    enum Tab: Hashable { case alerts, allowed }

    private var allowedSites: Set<String> { Set(allowed.map(\.site)) }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $tab) {
                Text("Alerts").tag(Tab.alerts)
                Text("Trusted sites").tag(Tab.allowed)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)

            switch tab {
            case .alerts: alertList
            case .allowed: allowedList
            }
        }
        .frame(minWidth: 520, minHeight: 360)
    }

    // MARK: - Alerts

    @ViewBuilder private var alertList: some View {
        if alerts.isEmpty {
            empty("No alerts yet. The sea is calm.")
        } else {
            List(alerts) { record in
                AlertRow(record: record, isAllowed: allowedSites.contains(record.site)) {
                    state.allowAgain(record.site)
                }
            }
            HStack {
                Text("Only the site's address is kept, never the full link.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Clear history", role: .destructive) { state.clearHistory() }
            }
            .padding(12)
        }
    }

    // MARK: - Allowlist

    @ViewBuilder private var allowedList: some View {
        if allowed.isEmpty {
            empty("No trusted sites. Tap “This is safe” on an alert to add one.")
        } else {
            List(allowed) { site in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: site.site).font(.body.monospaced())
                        Text("Trusted \(site.date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Remove") { state.removeFromAllowlist(site.site) }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func empty(_ text: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            Image("MascotSafe")
                .resizable()
                .scaledToFit()
                .frame(height: 90)
                .accessibilityHidden(true)
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AlertRow: View {
    let record: AlertRecord
    let isAllowed: Bool
    let onTrust: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            badge
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: record.host)
                    .font(.body.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let reason = record.reasons.first {
                    Text(reason).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(actionText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !isAllowed, !record.site.isEmpty {
                Button("Trust site", action: onTrust).controlSize(.small)
            }
        }
        .padding(.vertical, 3)
    }

    private var badge: some View {
        let phishing = record.verdict == .phishing
        return Text(phishing ? "Phishing" : "Suspicious")
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(phishing ? Color(red: 0.75, green: 0.22, blue: 0.17) : Color(red: 0.66, green: 0.43, blue: 0))
            .clipShape(Capsule())
            .frame(width: 84, alignment: .leading)
    }

    private var actionText: String {
        switch record.action {
        case .noAnswer: String(localized: "No answer")
        case .gotIt: String(localized: "Got it")
        case .markedSafe: String(localized: "Marked as safe")
        case .timedOut: String(localized: "Swam away")
        }
    }
}
