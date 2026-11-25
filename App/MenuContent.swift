import SwiftUI

struct MenuContent: View {
    let state: AppState

    var body: some View {
        Text(statusText)

        Divider()

        if state.status.isPaused {
            Button("Retomar") { state.resume() }
        } else {
            Menu("Pausar") {
                Button("15 minutos") { state.pause(for: 15 * 60) }
                Button("1 hora") { state.pause(for: 60 * 60) }
                Button("Até reiniciar o app") { state.pause(for: nil) }
            }
        }

        Button("Permissões…") { state.showPermissions() }

        Button("Histórico") {}
            .disabled(true) // Placeholder until the history issue lands.

        Divider()

        Button("Sair") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private var statusText: LocalizedStringKey {
        if !state.permissions.snapshot.isReady { return "Dormindo: faltam permissões" }
        switch state.status {
        case .active: return "Ativo"
        case .paused(until: .some(let date)): return "Pausado até \(date.formatted(date: .omitted, time: .shortened))"
        case .paused(until: .none): return "Pausado"
        }
    }
}
