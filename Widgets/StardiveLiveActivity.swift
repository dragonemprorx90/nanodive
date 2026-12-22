// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct StardiveWidgetsBundle: WidgetBundle {
    var body: some Widget {
        StardiveLiveActivity()
    }
}

struct StardiveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StardiveActivityAttributes.self) { context in
            ExpandedCard(state: context.state)
                .padding(16)
                .activityBackgroundTint(Color(red: 0.08, green: 0.02, blue: 0.12).opacity(0.9))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseIcon(phase: context.state.phase)
                        .font(.title2)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.label)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SessionButton(state: context.state)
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
                PhaseIcon(phase: context.state.phase)
            } compactTrailing: {
                Text(context.state.countdown.map { "\(context.state.label) \($0)" } ?? context.state.label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 92)
            } minimal: {
                PhaseIcon(phase: context.state.phase)
            }
            .keylineTint(context.state.phase.color)
        }
    }
}

private struct PhaseIcon: View {
    let phase: StardiveActivityAttributes.Phase

    var body: some View {
        Image(systemName: phase.symbol)
            .foregroundStyle(phase.color)
            .contentTransition(.symbolEffect(.replace))
    }
}

/// Cancel while a risky action counts down; otherwise Stop, which ends the session.
private struct SessionButton: View {
    let state: StardiveActivityAttributes.ContentState

    var body: some View {
        if let seconds = state.countdown {
            Button(intent: CancelConfirmationIntent()) {
                Label("Cancel (\(seconds))", systemImage: "xmark")
                    .font(.caption.weight(.semibold))
            }
            .tint(.orange)
        } else {
            Button(intent: StopSessionIntent()) {
                Label("Stop", systemImage: "stop.fill")
                    .font(.caption.weight(.semibold))
            }
            .tint(.crimson)
        }
    }
}

private struct ExpandedCard: View {
    let state: StardiveActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            PhaseIcon(phase: state.phase)
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.label)
                    .font(.headline)
                    .foregroundStyle(.white)
                if !state.heard.isEmpty {
                    Text(state.heard)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
            }
            Spacer()
            SessionButton(state: state)
        }
    }
}
