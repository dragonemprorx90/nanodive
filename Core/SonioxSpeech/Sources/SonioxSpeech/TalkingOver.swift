import Foundation

/// Drops the app's own spoken reply from what the microphone heard, for what echo cancelling lets through.
/// shortcut: a command that repeats three or more words of a reply just spoken is taken for echo; say it again after the reply.
public enum EchoFilter {
    private static let halts: Set = ["stop", "cancel", "nevermind", "توقف", "وقف", "قف", "الغ", "الغاء", "خلاص"]

    /// The user's own words in `heard`, or nil when all of it was the app speaking `spoken`.
    public static func clean(_ heard: String, spoken: String) -> String? {
        let tokens = heard.split(whereSeparator: \.isWhitespace).filter { !word($0).isEmpty }
        let words = tokens.map(word)
        let said = spoken.split(whereSeparator: \.isWhitespace).map(word).filter { !$0.isEmpty }
        // A short "stop" always gets through, whatever the app is saying.
        if words.count <= 3, words.contains(where: halts.contains) { return heard }
        guard !words.isEmpty, !said.isEmpty else { return words.isEmpty ? nil : heard }

        var own = Array(repeating: true, count: words.count)
        let shortest = min(3, words.count)
        for start in words.indices {
            for from in said.indices {
                var run = 0
                while start + run < words.count, from + run < said.count, words[start + run] == said[from + run] { run += 1 }
                if run >= shortest { for index in start..<start + run { own[index] = false } }
            }
        }
        let left = own.filter { $0 }.count
        // Mostly the app's sentence, with at most one word in five misheard, is still the app's sentence.
        let foreign = words.filter { !said.contains($0) }.count
        if left == 0 || (left * 2 <= words.count && foreign * 5 <= words.count) { return nil }
        return left == words.count ? heard : tokens.indices.filter { own[$0] }.map { String(tokens[$0]) }.joined(separator: " ")
    }

    private static func word(_ token: Substring) -> String {
        // Without accents, hamzas and vowel marks, which a recognizer may write differently from the reply.
        String(String.UnicodeScalarView(token.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) && $0.properties.generalCategory != .nonspacingMark
        }))
    }
}

/// Decides from the microphone level, checked ten times a second, when the user talks over a reply.
public struct BargeIn {
    public enum Change: Equatable { case pause, resume }

    /// Rises after each false alarm, so a loud room or leftover echo stops interrupting.
    private(set) var threshold: Float = 0.15
    private var loudChecks = 0
    private var quietChecks = 0
    private var paused = false

    public init() {}

    public mutating func check(level: Float) -> Change? {
        let loud = level >= threshold
        if paused {
            quietChecks = loud ? 0 : quietChecks + 1
            // Two quiet seconds without words from the recognizer: it was only noise.
            guard quietChecks >= 20 else { return nil }
            restart()
            threshold = min(threshold * 1.5, 0.6)
            return .resume
        }
        loudChecks = loud ? loudChecks + 1 : 0
        guard loudChecks >= 3 else { return nil }
        paused = true
        return .pause
    }

    /// Call when a reply starts or is dropped. What was learned about the room is kept.
    public mutating func restart() {
        (loudChecks, quietChecks, paused) = (0, 0, false)
    }
}
