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
                Text(snapshot.isReady ? "Tudo certo!" : "Preciso de algumas permissões")
                    .font(.title2.bold())
                Text("Assim eu consigo ver o endereço do site que você está abrindo e avisar se parecer falso. Tudo acontece no seu Mac: nada do que eu vejo sai do computador.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                accessibilityRow
                ForEach(snapshot.installedBrowsers, id: \.self) { browserRow($0) }
            }

            Text("Basta liberar um dos navegadores.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button(snapshot.isReady ? "Concluir" : "Depois") { onClose() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(28)
        .frame(width: 440)
    }

    // MARK: - Rows

    private var accessibilityRow: some View {
        PermissionRow(
            title: String(localized: "Acessibilidade"),
            detail: "Para perceber quando você troca de aba ou de site.",
            granted: snapshot.accessibilityGranted
        ) {
            Button("Abrir ajustes") { permissions.requestAccessibility() }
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
                Button("Abrir ajustes") { permissions.openAutomationSettings() }
            default:
                Button(state == .notRunning ? "Abrir e permitir" : "Permitir") {
                    Task { await permissions.requestAutomation(for: browser) }
                }
            }
        }
    }

    private func detail(for state: BrowserAutomation) -> LocalizedStringKey {
        switch state {
        case .denied: "Foi negado. Ative o app em Automação nos Ajustes do Sistema."
        case .notRunning: "Vou abrir o navegador para pedir a permissão."
        default: "Para ler o endereço da aba ativa."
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
                .accessibilityLabel(granted ? "Liberado" : "Pendente")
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
