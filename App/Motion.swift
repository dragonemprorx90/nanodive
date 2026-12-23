import SwiftUI
import UIKit

/// The eye, alive outside a session too.
struct LiveEye: View {
    let eye: EyeStyle
    var framesPerSecond = 30.0
    /// Radius of the iris as a share of the width.
    var share: CGFloat = 0.3
    @Environment(\.still) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: still)) { timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas(rendersAsynchronously: true) { context, size in
                context.withCGContext { page in
                    UIGraphicsPushContext(page)
                    var art = FloatingArtwork(size: size)
                    art.eye = eye
                    art.tint = eye.tint
                    art.time = time
                    art.turn = time * 0.8
                    art.drawEye(radius: size.width * (share + CGFloat(sin(time * 2)) * 0.008), in: page)
                    UIGraphicsPopContext()
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Sinks under the finger and springs back.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// Rises into place when its screen opens, in the order given.
private struct Arrival: ViewModifier {
    let order: Int
    @State private var arrived = false
    @Environment(\.still) private var still

    func body(content: Content) -> some View {
        content
            .opacity(arrived ? 1 : 0)
            .offset(y: arrived || still ? 0 : 26)
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.78).delay(Double(order) * 0.08)) { arrived = true }
            }
    }
}

extension View {
    func arrives(_ order: Int) -> some View { modifier(Arrival(order: order)) }
}

/// Holds pictures still when the user turned animations off, in Low Power Mode and with Reduce Motion.
private struct MotionSettings: ViewModifier {
    @AppStorage("animations") private var animations = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    func body(content: Content) -> some View {
        content
            .environment(\.still, !animations || reduced || savesPower)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
                savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }
}

extension View {
    func followsMotionSettings() -> some View { modifier(MotionSettings()) }
}
