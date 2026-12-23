// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AppIntents
import SwiftUI

@main
struct StardiveApp: App {
    @StateObject private var session = SessionController.shared

    init() {
        #if DEBUG
        DebugServer.shared.start()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
                .followsMotionSettings()
                .preferredColorScheme(.dark)
                .tint(session.eye.theme.accent)
                .environment(\.theme, session.eye.theme)
                // From the Talk widget. No link scheme is registered, so nothing else can open this.
                .onOpenURL { link in if link.host() == "talk" { Task { await session.talk() } } }
        }
    }
}

/// Starts a session from the Action Button, Shortcuts or Siri. It opens the app because iOS
/// only lets an app begin recording and request a Live Activity while it is in front.
struct StartSessionIntent: AppIntent {
    static var title: LocalizedStringResource = "Start OmniDive"
    static var description = IntentDescription("Start listening so you can tell your iPhone what to do.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await SessionController.shared.start()
        return .result()
    }
}

/// For Back Tap: starts OmniDive, or stops it without leaving the app in front.
struct ToggleSessionIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle OmniDive"
    static var description = IntentDescription("Turn OmniDive on, or off if it is listening.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try await SessionController.shared.toggle()
        return .result()
    }
}

/// For Shortcuts and automations: runs one command, starting OmniDive when it is off.
struct AskIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask OmniDive"
    static var description = IntentDescription("Tell OmniDive what to do, as if you had said it.")
    static var parameterSummary: some ParameterSummary { Summary("Ask OmniDive to \(\.$command)") }

    @Parameter(title: "Command", requestValueDialog: "What should OmniDive do?")
    var command: String

    @MainActor
    func perform() async throws -> some IntentResult {
        try await SessionController.shared.ask(command.trimmingCharacters(in: .whitespacesAndNewlines))
        return .result()
    }
}

struct StardiveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSessionIntent(),
            phrases: ["Start \(.applicationName)"],
            shortTitle: "Start OmniDive",
            systemImageName: "waveform"
        )
        AppShortcut(
            intent: ToggleSessionIntent(),
            phrases: ["Toggle \(.applicationName)"],
            shortTitle: "Toggle OmniDive",
            systemImageName: "power"
        )
        AppShortcut(
            intent: AskIntent(),
            phrases: ["Ask \(.applicationName)"],
            shortTitle: "Ask OmniDive",
            systemImageName: "bubble.left.fill"
        )
    }
}
