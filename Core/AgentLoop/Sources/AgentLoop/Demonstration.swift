import Foundation
import StardiveProtocol

/// The user shows how something is done on the phone while the assistant only looks.
///
/// The phone does not report touches, so what is kept is the names on each screen that came up;
/// the model works out from one screen to the next what must have been tapped.
struct Demonstration {
    /// What is being shown, in the user's words; empty when they did not say.
    let name: String
    let startedAt: Date
    private var entries: [Entry] = []

    private enum Entry {
        case screen(signature: [String], text: String)
        case said(String)
    }

    static let maxScreens = 50
    static let longest: TimeInterval = 300
    private static let maxNames = 45

    init(name: String, startedAt: Date) {
        self.name = name
        self.startedAt = startedAt
    }

    var screens: Int { entries.reduce(0) { if case .screen = $1 { $0 + 1 } else { $0 } } }
    /// One screen alone shows nothing being done.
    var showsSomething: Bool { screens > 1 }

    mutating func say(_ words: String) { entries.append(.said(words)) }

    /// Adds a look, unless it still shows the same screen; then only what was typed is brought up to date.
    mutating func see(_ look: Observation) {
        guard !look.unreadable else { return }
        let shown = look.elements.filter { !$0.isKey && $0.kind != "SecureTextField" && !($0.label.isEmpty && $0.identifier.isEmpty) }
        guard !shown.isEmpty else { return }
        // Typing and a running clock do not make a new screen.
        let signature = [look.appBundleID] + shown.map { $0.isTextInput ? $0.kind : "\($0.kind) \($0.label.filter { !$0.isNumber })" }
        let names = shown.prefix(Self.maxNames).map { "\($0.kind) \"\(($0.label.isEmpty ? $0.identifier : $0.label).prefix(60))\"" }
        let text = "app \(look.appBundleID.isEmpty ? "unknown" : look.appBundleID): "
            + names.joined(separator: ", ").replacingOccurrences(of: "\n", with: " ")
        let entry = Entry.screen(signature: signature, text: text)
        if let last = entries.lastIndex(where: { if case .screen = $0 { true } else { false } }),
           case .screen(signature, _) = entries[last] {
            entries[last] = entry
        } else {
            entries.append(entry)
        }
    }

    /// What the model is told happened.
    var record: String {
        var text = "The user has just shown you how to do something on this phone\(name.isEmpty ? "" : ": \"\(name)\""). "
            + "You only watched. Work out from each screen to the next what they tapped or typed, then keep it with learn. "
            + "Leave out detours, mistakes and NanoDive itself. Do nothing on the phone: no tap, no open.\nWhat came up, in order:\n"
        var number = 0
        for entry in entries {
            switch entry {
            case .screen(_, let screen):
                number += 1
                text += "Screen \(number), \(screen)\n"
            case .said(let words):
                text += "(the user said: \"\(words.prefix(200))\")\n"
            }
        }
        return text
    }

    // MARK: - Words

    /// What the user wants to show, when that is what the sentence announces: "let me show you how to
    /// order coffee" gives "order coffee", "watch me" gives "". Nil for any other sentence.
    static func announced(in utterance: String) -> String? {
        let words = LocalCommand.normalised(utterance)
        if ["watch", "watch this", "watch and learn", "watch what i do", "learn from me", "راقبني", "خلني اوريك"].contains(words) { return "" }
        let opening = #"^(?:(?:can|could) you )?(?:(?:let me|ill|i will|im going to|i am going to|i want to|i wanna) (?:show|teach) you|watch me|watch how i)"#
        guard let start = words.range(of: opening, options: .regularExpression) else { return nil }
        var rest = String(words[start.upperBound...]).trimmingCharacters(in: .whitespaces)
        // "I want to teach you" may go on in words; only "show" and "watch" promise something to see.
        if words[start].hasSuffix("teach you"), !rest.isEmpty { return nil }
        if words[start].hasSuffix("show you"), !rest.isEmpty,
           rest.range(of: #"^(?:how|this|something|what)\b"#, options: .regularExpression) == nil { return nil }
        rest = rest.replacingOccurrences(of: #"^(?:how (?:to|i|you)|how|do|doing|while i|and learn how to|and learn)(?: |$)"#, with: "", options: .regularExpression)
        return ["it", "this", "that", "something", "do it", "do this", "what i do", "its done", "it works"].contains(rest) ? "" : rest
    }

    /// Whether the sentence says that the showing is over.
    static func isFinished(_ utterance: String) -> Bool {
        ["done", "im done", "i am done", "all done", "finished", "im finished", "i finished", "thats it", "that is it", "thats all", "that is all",
         "thats how", "thats how you do it", "thats how i do it", "stop", "stop watching", "stop it", "got it", "did you get it", "did you get that",
         "learn it", "learn this", "learn that", "remember it", "remember this", "remember that", "save it", "خلصت", "خلاص", "انتهيت"]
            .contains(LocalCommand.normalised(utterance))
    }

    /// Whether a sentence still being spoken is teaching in words, so acting on its beginning would do the lesson instead of learning it.
    static func mayTeach(_ partial: String) -> Bool {
        let words = LocalCommand.normalised(partial) + " "
        return ["when i ", "whenever i ", "if i say ", "next time ", "from now ", "teach ", "learn ", "let me ", "ill teach ", "ill show ", "i want to teach ",
                "i want to show ", "watch me ", "watch how "].contains { words.hasPrefix($0) }
    }
}
