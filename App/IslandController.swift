// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import ActivityKit
import Foundation
import UIKit

/// Owns the session's Live Activity and keeps updates to a rate the system accepts.
@MainActor
final class IslandController {
    typealias State = StardiveActivityAttributes.ContentState

    private var activity: Activity<StardiveActivityAttributes>?
    private var shown: State?
    private var wanted: State?
    private var flush: Task<Void, Never>?
    private var lastUpdate = Date.distantPast
    private var hasIsland = true
    private var wantsDrop = false
    private var droppedAt = Date.distantPast
    /// Called when the card comes down over the app in front.
    var onDrop: () -> Void = {}
    private(set) var updatesSent = 0
    private(set) var lastError = ""

    /// Shortest gap between two updates.
    private let minimumInterval: TimeInterval = 0.25

    var isShowing: Bool { activity != nil }

    func start(_ state: State) async {
        hasIsland = Self.phoneHasIsland
        // A crash or a force quit can leave an old activity behind.
        let old = Activity<StardiveActivityAttributes>.activities
        Task { for activity in old { await activity.end(nil, dismissalPolicy: .immediate) } }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            lastError = "Live Activities are turned off for OmniDive."
            return
        }
        do {
            activity = try Activity.request(
                attributes: StardiveActivityAttributes(startedAt: .now),
                content: ActivityContent(state: state, staleDate: nil)
            )
            shown = state
            wanted = state
            lastUpdate = .now
            lastError = ""
        } catch {
            lastError = error.localizedDescription
        }
    }

    func set(_ state: State) {
        guard activity != nil, state != wanted else { return }
        wanted = state
        schedule()
    }

    /// Brings the card down over the app in front, when the user speaks. iOS shows it for a few seconds only.
    func drop() {
        guard activity != nil, !hasIsland, Date.now.timeIntervalSince(droppedAt) > 4,
              UIApplication.shared.applicationState != .active else { return }
        wantsDrop = true
        droppedAt = .now
        schedule()
    }

    private func schedule() {
        guard flush == nil else { return }
        let wait = max(0, minimumInterval - Date.now.timeIntervalSince(lastUpdate))
        flush = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            await self?.send()
        }
    }

    func end(showing final: State? = nil) async {
        flush?.cancel()
        flush = nil
        guard let activity else { return }
        self.activity = nil
        let content = final.map { ActivityContent(state: $0, staleDate: nil) }
        await activity.end(content, dismissalPolicy: final == nil ? .immediate : .after(.now + 3))
        shown = nil
        wanted = nil
        wantsDrop = false
    }

    /// iOS has no API for this. The top inset is 59 points or more on phones with a Dynamic
    /// Island and at most 50 on phones with a notch or a Home button.
    private static var phoneHasIsland: Bool {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return (windows.map(\.safeAreaInsets.top).max() ?? 0) > 54
    }

    private func send() async {
        flush = nil
        guard let activity, let wanted, wanted != shown || wantsDrop else { return }
        let dropping = wantsDrop
        wantsDrop = false
        let countdownBegan = wanted.countdown != nil && shown?.countdown == nil
        // Without an island nothing shows over other apps, so results come down as a banner too.
        let finished = !hasIsland && wanted.phase != shown?.phase && (wanted.phase == .done || wanted.phase == .error)
            // Its answer came down a moment ago.
            && !(wanted.heard == shown?.heard && Date.now.timeIntervalSince(droppedAt) < 4)
        let alert = countdownBegan || finished || dropping ? AlertConfiguration(
            title: "OmniDive", body: LocalizedStringResource(stringLiteral: wanted.heard),
            // A sound at every sentence and answer would be heard by the microphone too.
            sound: countdownBegan || wanted.phase == .error ? .default : .named("quiet.caf")) : nil
        if alert != nil, !hasIsland { onDrop() }
        await activity.update(ActivityContent(state: wanted, staleDate: nil), alertConfiguration: alert)
        shown = wanted
        lastUpdate = .now
        updatesSent += 1
        // A newer state may have arrived while the update was in flight.
        if self.wanted != shown || wantsDrop { schedule() }
    }
}
