import Detection
import SwiftUI

/// Opt-in screen for Google Safe Browsing, explaining exactly what's sent.
struct SafeBrowsingSettingsView: View {
    let model: SafeBrowsingModel
    @State private var isEnabled = false
    @State private var apiKey = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Google Safe Browsing").font(.title2.bold())
            Text("Optional extra protection. Off by default.")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Label("A list of short codes for known scam sites is downloaded from Google.", systemImage: "arrow.down.circle")
                Label("Each site you visit is turned into codes on your Mac and compared with that list.", systemImage: "lock.shield")
                Label("Only on a match, a 4-byte code (never the address) is sent to Google to confirm it.", systemImage: "arrow.up.circle")
                Label("Google still sees your IP address when the app talks to it.", systemImage: "exclamationmark.triangle")
            }
            .font(.callout)

            Toggle("Use Google Safe Browsing", isOn: $isEnabled)
            TextField("Your API key", text: $apiKey)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .disabled(!isEnabled)
            Text("Free for non-commercial use. Create a key in the Google Cloud console with the Safe Browsing API turned on. It's stored in your Keychain.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let error = model.lastError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Save") { model.apply(.init(isEnabled: isEnabled, apiKey: apiKey.trimmingCharacters(in: .whitespaces))) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .onAppear {
            isEnabled = model.settings.isEnabled
            apiKey = model.settings.apiKey
        }
    }
}
