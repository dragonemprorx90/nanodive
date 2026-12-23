// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct StardiveWidgetsBundle: WidgetBundle {
    var body: some Widget {
        StardiveLiveActivity()
        TalkWidget()
    }
}

struct StardiveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StardiveActivityAttributes.self) { context in
            ExpandedCard(state: context.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MiniEye(state: context.state)
                        .frame(width: 40, height: 40)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SessionButton(state: context.state, narrow: true)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.heard.isEmpty ? "Say what you want done." : context.state.heard)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 6)
                }
            } compactLeading: {
                MiniEye(state: context.state).frame(width: 24, height: 24)
            } compactTrailing: {
                Text(context.state.countdown.map { "\(context.state.title) \($0)" } ?? context.state.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 92)
            } minimal: {
                MiniEye(state: context.state).frame(width: 24, height: 24)
            }
            .keylineTint(context.state.phase.color(context.state.theme))
        }
    }
}

/// The chosen eye, as on the voice screen: its light takes the colour of what is being done, and it turns with every step.
private struct MiniEye: View {
    let state: StardiveActivityAttributes.ContentState
    /// Rings around it, where there is room.
    var rings = false

    private var turn: Double {
        switch state.phase {
        case .listening, .done, .error: 0
        case .thinking: 0.7
        case .acting: 1.4
        case .confirming: 2.1
        }
    }

    var body: some View {
        let eye = EyeStyle.named(state.eye)
        EyePicture(eye: eye, tint: state.phase == .listening ? eye.tint : UIColor(state.phase.color(state.theme)), radius: rings ? 58 : 78, turn: turn)
            .clipShape(Circle().scale(rings ? 2 : 1))
            .accessibilityHidden(true)
    }
}

/// Cancel while a risky action counts down; otherwise Stop, which ends the session.
private struct SessionButton: View {
    let state: StardiveActivityAttributes.ContentState
    /// Beside the camera cutout there is no room for the word.
    var narrow = false

    var body: some View {
        if let seconds = state.countdown {
            Button(intent: CancelConfirmationIntent()) {
                Label("Cancel (\(seconds))", systemImage: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .tint(.orange)
        } else {
            HStack(spacing: 6) {
                Button(intent: OpenCameraIntent()) {
                    Label("Camera", systemImage: "camera.fill")
                        .labelStyle(.iconOnly)
                        .font(.caption.weight(.semibold))
                }
                .tint(state.theme.glow)
                Button(intent: StopSessionIntent()) {
                    if narrow {
                        Label("Stop", systemImage: "stop.fill").labelStyle(.iconOnly).font(.caption.weight(.semibold))
                    } else {
                        Label("Stop", systemImage: "stop.fill").font(.caption.weight(.semibold))
                    }
                }
                .tint(state.theme.accent)
            }
        }
    }
}

/// The voice screen in small: the eye with its rings on the left, on the app's own background.
private struct ExpandedCard: View {
    let state: StardiveActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 10) {
            MiniEye(state: state, rings: true)
                .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 2) {
                if !state.isAnswer {
                    Text(state.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                Text(state.heard.isEmpty ? "Say what you want done." : state.heard)
                    .font(state.isAnswer ? .body.weight(.medium) : .subheadline)
                    .foregroundStyle(.white.opacity(state.isAnswer ? 1 : 0.7))
                    .lineLimit(state.isAnswer ? 4 : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            SessionButton(state: state, narrow: true)
        }
        .padding(.vertical, 6)
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .background {
            ZStack {
                Color.black
                RadialGradient(colors: [state.theme.accent.opacity(0.45), .clear], center: .leading, startRadius: 0, endRadius: 230)
                RadialGradient(colors: [state.theme.glow.opacity(0.3), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 200)
            }
        }
    }
}
