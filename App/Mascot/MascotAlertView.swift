import SwiftUI

/// State shared between the panel controller and its SwiftUI view.
@MainActor
@Observable
final class MascotAlertModel {
    var alert: MascotAlert
    /// Drives the swim-in and swim-out.
    var isPresented = false
    var isHovering = false

    init(alert: MascotAlert) {
        self.alert = alert
    }
}

/// The fish and its speech bubble. Swims in from the screen edge on appearing.
struct MascotAlertView: View {
    let model: MascotAlertModel
    let onGotIt: () -> Void
    let onSafe: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bobbing = false

    private static let width: CGFloat = 560

    var body: some View {
        HStack(alignment: .bottom, spacing: -6) {
            bubble
            fish
        }
        .padding(20)
        .frame(width: Self.width, alignment: .trailing)
        .offset(x: model.isPresented || reduceMotion ? 0 : Self.width)
        .opacity(model.isPresented || !reduceMotion ? 1 : 0)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.8, dampingFraction: 0.72), value: model.isPresented)
        .onHover { model.isHovering = $0 }
        .onAppear { bobbing = true }
    }

    // MARK: - Fish

    private var fish: some View {
        Image(model.alert.imageName)
            .resizable()
            .scaledToFit()
            .frame(width: 118)
            .scaleEffect(x: -1) // face the bubble
            .rotationEffect(.degrees(reduceMotion ? 0 : (bobbing ? -3 : 3)))
            .offset(y: reduceMotion ? 0 : (bobbing ? -5 : 3))
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: bobbing)
            .accessibilityHidden(true)
    }

    // MARK: - Bubble

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.alert.title)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Spacer(minLength: 8)
                levelBadge
            }

            addressText
                .font(.system(.callout, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.alert.reasons, id: \.self) { reason in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("•")
                        Text(reason).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }
            }

            HStack {
                Button("Got it", action: onGotIt)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                // Without a site there's nothing to remember, so the button would be a lie.
                if model.alert.canTrust {
                    Button("This is safe", action: onSafe)
                        .buttonStyle(.bordered)
                }
            }
            .controlSize(.regular)
            .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 400, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
    }

    private var levelBadge: some View {
        Text(model.alert.levelName)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(model.alert.verdict == .phishing ? Color(red: 0.75, green: 0.22, blue: 0.17) : Color(red: 0.66, green: 0.43, blue: 0))
            .clipShape(Capsule())
    }

    /// The site's own domain in bold, everything in front of it dimmed: that's the part to read.
    private var addressText: Text {
        let host = model.alert.host
        guard let domain = model.alert.registrableDomain, host.hasSuffix(domain) else {
            return Text(verbatim: host).bold()
        }
        var prefix = AttributedString(String(host.dropLast(domain.count)))
        prefix.foregroundColor = .secondary
        var site = AttributedString(domain)
        site.inlinePresentationIntent = .stronglyEmphasized
        return Text(prefix + site)
    }
}
