import SwiftUI

/// Covers the app while a session runs: the orb, what was heard or answered, and Stop.
struct VoiceScreen: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Orb(view: session.floating.view)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Text(session.label)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: session.label)
                    .font(.title2.weight(.semibold))
                    .padding(.top, 40)
                    .arrives(1)
                Spacer()
                Text(session.heard.isEmpty ? "Say what you want done." : session.heard)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.2), value: session.heard)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, 28)
                    .arrives(2)
                Button {
                    Task { await session.stop() }
                } label: {
                    Label("Stop", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.title2.weight(.semibold))
                        .frame(width: 68, height: 68)
                        .background(.white.opacity(0.15), in: Circle())
                }
                .buttonStyle(PressStyle())
                .disabled(session.isStopping)
                .accessibilityIdentifier("talk-button")
                .padding(.vertical, 28)
                .arrives(3)
            }
        }
    }

    private struct Orb: UIViewRepresentable {
        let view: UIView
        func makeUIView(context: Context) -> UIView {
            // The session's one view moves here; a container keeps SwiftUI from owning it.
            let container = UIView()
            view.frame = container.bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            container.addSubview(view)
            return container
        }
        func updateUIView(_: UIView, context: Context) {}
    }
}
