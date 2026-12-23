import SwiftUI

/// NanoDive's colours: black, red and purple, as in its icon.
extension Color {
    static let crimson = Color(red: 1, green: 0.16, blue: 0.27)
    static let violet = Color(red: 0.70, green: 0.36, blue: 1)
    static let magenta = Color(red: 0.90, green: 0.18, blue: 0.62)
}

/// The app's colours, taken from the chosen eye. Codable, because the Live Activity gets them too.
struct Theme: Codable, Hashable {
    struct Shade: Codable, Hashable {
        var red, green, blue: Double
        var color: Color { Color(red: red, green: green, blue: blue) }
        func mixed(with other: Shade) -> Shade {
            Shade(red: (red + other.red) / 2, green: (green + other.green) / 2, blue: (blue + other.blue) / 2)
        }
        /// WCAG's contrast with another shade: 4.5 is enough for text, 3 for large text.
        func contrast(with other: Shade) -> Double {
            (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
        }
        /// Lightened just enough to read as text on the app's dark background.
        var readable: Shade {
            var shade = self
            while shade.contrast(with: Shade(red: 0.12, green: 0.05, blue: 0.1)) < 4.5 {
                shade = Shade(red: shade.red + (1 - shade.red) * 0.05, green: shade.green + (1 - shade.green) * 0.05, blue: shade.blue + (1 - shade.blue) * 0.05)
            }
            return shade
        }
        private var luminance: Double {
            func linear(_ part: Double) -> Double { part <= 0.03928 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
    }

    var main = Shade(red: 1, green: 0.16, blue: 0.27)
    var second = Shade(red: 0.70, green: 0.36, blue: 1)

    var accent: Color { main.color }
    var glow: Color { second.color }
    var blend: Color { main.mixed(with: second).color }
    /// Behind rows and cards.
    var card: Color { blend.opacity(0.17) }
    /// Text on a button filled from `accent` to `blend`: light eyes need dark text.
    var ink: Color {
        let white = Shade(red: 1, green: 1, blue: 1), black = Shade(red: 0, green: 0, blue: 0)
        // The Talk button runs from the main colour to the blend.
        func worst(_ ink: Shade) -> Double { min(ink.contrast(with: main), ink.contrast(with: main.mixed(with: second))) }
        return worst(white) >= 3 || worst(white) >= worst(black) ? .white : .black
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme()
}

extension StardiveActivityAttributes.Phase {
    func color(_ theme: Theme) -> Color {
        switch self {
        case .listening: theme.accent
        case .thinking: theme.glow
        case .acting: theme.blend
        case .confirming: .yellow
        case .done: .green
        case .error: .orange
        }
    }
}

extension EnvironmentValues {
    /// Whether pictures hold still; set by `followsMotionSettings()`.
    @Entry var still = false
}

struct Backdrop: View {
    @Environment(\.still) private var still
    @Environment(\.theme) private var theme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = sin(time * 0.7) * 0.06
            ZStack {
                Color.black
                RadialGradient(colors: [theme.accent.opacity(0.34 + breath), .clear], center: .top, startRadius: 0, endRadius: 480)
                RadialGradient(colors: [theme.glow.opacity(0.22 - breath), .clear], center: .bottom, startRadius: 0, endRadius: 420)
                // The rings around the eye drift outward.
                Canvas { context, size in
                    for ring in 0..<7 {
                        let radius = 65 * (Double(ring) + (time * 0.12).truncatingRemainder(dividingBy: 1))
                        let shade = 0.30 * min(1, radius / 65) * (1 - radius / 455)
                        let circle = Path(ellipseIn: CGRect(x: size.width / 2 - radius, y: 130 - radius, width: radius * 2, height: radius * 2))
                        context.stroke(circle, with: .color(theme.glow.opacity(shade)), lineWidth: 1.5)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct ThemedForm<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(theme.card) }
            .scrollContentBackground(.hidden)
            .background(Backdrop())
    }
}
