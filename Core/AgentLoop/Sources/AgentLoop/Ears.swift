import Foundation

/// Decides which speech is meant for the assistant: everything, or, while it was told to ignore
/// the user's voice, only what follows its name ("Musa, open YouTube").
public struct Ears: Sendable {
    public enum Heard: Equatable, Sendable {
        /// An instruction, without the name.
        case act(String)
        /// Not meant for the assistant.
        case ignored
        /// Only the name. The next sentence counts without it.
        case called
        /// The user asked for one of these, and nothing else.
        case nowIgnoring, nowListening
    }

    /// Whether speech without the name is ignored.
    public private(set) var onlyWhenCalled: Bool
    private var untilTaskEnds = false
    private var calledAt: Date?
    /// How long after the bare name a sentence still counts.
    private static let patience: TimeInterval = 8

    public init(onlyWhenCalled: Bool = false) {
        self.onlyWhenCalled = onlyWhenCalled
    }

    /// Call with each finished sentence. `busy` is whether a task is running.
    public mutating func hear(_ spoken: String, at now: Date, busy: Bool) -> Heard {
        let text: String
        if let rest = Self.afterName(spoken, anywhere: onlyWhenCalled) {
            guard rest.contains(where: \.isLetter) else {
                calledAt = now
                return .called
            }
            text = rest
        } else {
            guard !onlyWhenCalled || calledAt.map({ now.timeIntervalSince($0) <= Self.patience }) == true else { return .ignored }
            text = spoken
        }
        calledAt = nil
        let words = LocalCommand.normalised(text)
        if Self.listen.contains(words) {
            onlyWhenCalled = false
            untilTaskEnds = false
            return .nowListening
        }
        guard !words.contains("dont ignore"), !words.contains("stop ignoring"),
              let asked = Self.ignore.first(where: { " \(words) ".contains(" \($0) ") }) else { return .act(text) }
        // "While you're playing" ends with the game.
        let whileBusy = Self.during.contains { " \(words) ".contains(" \($0) ") }
        let rest = Self.around(asked, in: words)
        onlyWhenCalled = true
        untilTaskEnds = busy || whileBusy || !rest
        return rest ? .nowIgnoring : .act(text)
    }

    /// The part of an unfinished sentence that is meant for the assistant; nil when none is so far.
    public func hear(partial: String, at now: Date) -> String? {
        if let rest = Self.afterName(partial, anywhere: onlyWhenCalled) { return rest.contains(where: \.isLetter) ? rest : nil }
        guard onlyWhenCalled else { return partial }
        return calledAt.map { now.timeIntervalSince($0) <= Self.patience } == true ? partial : nil
    }

    /// Call when a task has ended. Returns true when that ends the ignoring too.
    public mutating func taskEnded() -> Bool {
        guard onlyWhenCalled, untilTaskEnds else { return false }
        onlyWhenCalled = false
        untilTaskEnds = false
        return true
    }

    // MARK: - Words

    /// The name as speech recognition writes it, run together with the next word too ("MusaOpen YouTube").
    /// "Musa's" is about a person. Its first name, Omni, still works.
    private static let name = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])(?i:m(?:u|oo|ou|o)(?:ss?|z)ah?|omni ?dive|omn(?:i|y|ie|ey|ee)|ohmni|موس[ىي]|[اأ]ومن[ىي])(?:(?![\p{L}\p{N}]|['’]s)|(?=\p{Lu}))"#)
    private static let greetings: Set<String> = ["", "hey", "hi", "ok", "okay", "yo", "hello", "يا"]

    /// What follows the name, or nil without it. Unless `anywhere`, only a greeting may come before it.
    private static func afterName(_ text: String, anywhere: Bool) -> String? {
        guard let match = name.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        let before = text[..<range.lowerBound].lowercased().filter(\.isLetter)
        guard anywhere || greetings.contains(before) else { return nil }
        return String(text[range.upperBound...].drop { !$0.isLetter && !$0.isNumber })
    }

    private static let ignore: [String] = {
        let whose = ["my voice", "me", "what i say", "everything i say", "everyone", "everybody", "us", "the noise", "other voices"]
        return ["ignore", "dont listen to", "do not listen to", "stop listening to"].flatMap { verb in whose.map { "\(verb) \($0)" } }
            + ["only listen when", "only listen to me when", "only answer when"].flatMap { verb in
                ["i say musa", "i say omni", "i call you"].map { "\(verb) \($0)" }
            }
            + ["stop listening",
               "تجاهل صوتي", "تجاهلني", "لا تسمعني", "لا تسمع صوتي", "لا تستمع لي", "طنشني"]
    }()
    private static let listen: Set<String> = [
        "listen", "listen to me", "listen to me again", "listen again", "you can listen", "you can listen to me", "you can listen again",
        "you can listen to me again", "start listening", "start listening to me", "start listening again", "stop ignoring me",
        "stop ignoring my voice", "dont ignore me", "dont ignore my voice", "dont ignore me anymore",
        "اسمعني", "استمع لي", "اسمع صوتي", "ارجع اسمعني",
    ]
    private static let during = ["while", "during", "until you finish", "until youre done", "until the game", "till you finish",
                                 "وانت", "اثناء", "لما", "لين تخلص"]

    /// Whether a sentence only asks to be ignored. What may stand around the request: how long, and until when.
    private static func around(_ request: String, in words: String) -> Bool {
        guard let range = words.range(of: request) else { return false }
        let before = words[..<range.lowerBound].split(separator: " ")
        let after = words[range.upperBound...].split(separator: " ").joined(separator: " ")
        guard before.allSatisfy({ ["can", "could", "you", "and", "so", "from", "on"].contains($0) }) else { return false }
        return after.isEmpty || (during + ["until", "unless", "from", "for", "when", "till", "الا", "حتى", "لين"]).contains { after.hasPrefix($0) }
    }
}
