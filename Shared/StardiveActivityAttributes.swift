// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import ActivityKit
import Foundation

/// What the Dynamic Island and Lock Screen show while a session runs.
struct StardiveActivityAttributes: ActivityAttributes {
    enum Phase: String, Codable, Hashable {
        case listening, thinking, acting, confirming, done, error
    }

    struct ContentState: Codable, Hashable {
        var phase: Phase
        /// One or two words for the compact island, such as "Listening" or "Typing".
        var label: String
        /// The latest thing the user said, an answer, or what is about to happen.
        var heard: String
        /// Whole seconds left before a risky action runs; nil when nothing is pending.
        var countdown: Int?
        var theme = Theme()
        /// The id of the chosen eye.
        var eye = ""

        /// Whether `heard` is an answer: then it needs no title.
        var isAnswer: Bool { !heard.isEmpty && (label == "Done" || label == "Answering") }
        /// The eye already says that it listens.
        var title: String { label == "Listening" ? "OmniDive" : label }
    }

    var startedAt: Date
}
