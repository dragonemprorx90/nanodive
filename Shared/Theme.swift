import SwiftUI

/// OmniDive's colours: black, red and purple, as in its icon.
extension Color {
    static let crimson = Color(red: 1, green: 0.16, blue: 0.27)
    static let violet = Color(red: 0.70, green: 0.36, blue: 1)
    static let magenta = Color(red: 0.90, green: 0.18, blue: 0.62)
    /// Behind rows and cards.
    static let card = Color(red: 0.75, green: 0.16, blue: 0.36).opacity(0.17)
}

extension StardiveActivityAttributes.Phase {
    var color: Color {
        switch self {
        case .listening: .crimson
        case .thinking: .violet
        case .acting: .magenta
        case .confirming: .yellow
        case .done: .green
        case .error: .orange
        }
    }
}

struct Backdrop: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = sin(time * 0.7) * 0.06
            ZStack {
                Color.black
                RadialGradient(colors: [.crimson.opacity(0.34 + breath), .clear], center: .top, startRadius: 0, endRadius: 480)
                RadialGradient(colors: [.violet.opacity(0.22 - breath), .clear], center: .bottom, startRadius: 0, endRadius: 420)
                // The rings around the eye drift outward.
                Canvas { context, size in
                    for ring in 0..<7 {
                        let radius = 65 * (Double(ring) + (time * 0.12).truncatingRemainder(dividingBy: 1))
                        let shade = 0.30 * min(1, radius / 65) * (1 - radius / 455)
                        let circle = Path(ellipseIn: CGRect(x: size.width / 2 - radius, y: 130 - radius, width: radius * 2, height: radius * 2))
                        context.stroke(circle, with: .color(.violet.opacity(shade)), lineWidth: 1.5)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct ThemedForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Color.card) }
            .scrollContentBackground(.hidden)
            .background(Backdrop())
    }
}
