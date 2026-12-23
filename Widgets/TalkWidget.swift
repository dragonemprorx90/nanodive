import AppIntents
import SwiftUI
import WidgetKit

/// An eye on the Home or Lock Screen: a tap opens NanoDive and starts listening.
struct TalkWidget: Widget {
    static let link = URL(string: "nanodive://talk")!

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "talk", intent: ChooseEyeIntent.self, provider: EyeProvider()) { entry in
            TalkWidgetView(eye: entry.eye)
                .widgetURL(Self.link)
        }
        .configurationDisplayName("Talk")
        .description("Tap the eye and say what you want done. Hold it to choose another eye.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

/// The widget cannot see the app's settings, so the eye is chosen on the widget itself.
struct ChooseEyeIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Choose Eye"

    @Parameter(title: "Eye")
    var eye: EyeChoice?
}

struct EyeChoice: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Eye"
    static var defaultQuery = EyeQuery()

    let id: String
    var displayRepresentation: DisplayRepresentation {
        let eye = EyeStyle.named(id)
        return DisplayRepresentation(title: "\(eye.title)", subtitle: "\(eye.group.rawValue)")
    }
}

struct EyeQuery: EntityStringQuery {
    func entities(for ids: [String]) async -> [EyeChoice] { ids.map(EyeChoice.init) }
    func entities(matching text: String) async -> [EyeChoice] { EyeStyle.matching(text).map { EyeChoice(id: $0.id) } }
    func suggestedEntities() async -> [EyeChoice] { EyeStyle.all.map { EyeChoice(id: $0.id) } }
}

struct EyeEntry: TimelineEntry {
    let date = Date()
    let eye: EyeStyle
}

struct EyeProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> EyeEntry { EyeEntry(eye: .named(nil)) }
    func snapshot(for choice: ChooseEyeIntent, in context: Context) async -> EyeEntry { EyeEntry(eye: .named(choice.eye?.id)) }
    func timeline(for choice: ChooseEyeIntent, in context: Context) async -> Timeline<EyeEntry> {
        Timeline(entries: [await snapshot(for: choice, in: context)], policy: .never)
    }
}

struct TalkWidgetView: View {
    let eye: EyeStyle
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                // The Lock Screen shows one colour, in which most eyes are a plain disc.
                Image(systemName: "eye.fill").font(.title)
            } else {
                EyePicture(eye: eye)
            }
        }
        .accessibilityLabel("Talk to NanoDive")
        .containerBackground(for: .widget) {
            if family == .accessoryCircular { AccessoryWidgetBackground() } else { Color.black }
        }
    }
}

struct EyePicture: View {
    let eye: EyeStyle
    var tint: UIColor?
    var radius: CGFloat = 58
    var turn = 0.0

    var body: some View {
        Image(uiImage: UIGraphicsImageRenderer(size: CGSize(width: 170, height: 170)).image { page in
            var art = EyeArtwork(size: CGSize(width: 170, height: 170))
            art.eye = eye
            art.tint = tint ?? eye.tint
            art.turn = turn
            art.drawEye(radius: radius, in: page.cgContext)
        })
        .resizable()
        .widgetAccentedRenderingMode(.fullColor)
        .scaledToFill()
    }
}
