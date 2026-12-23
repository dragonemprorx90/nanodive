import Foundation
import StardiveProtocol

/// What the assistant keeps between sessions: facts the user told it about themselves, and the latest
/// finished instructions, so that a follow-up still makes sense after a restart. Without a file it forgets on exit.
public final class LongMemory: @unchecked Sendable {
    public static let maxFacts = 60
    static let maxLength = 200
    /// How long, and for how many instructions, a follow-up can lean on earlier answers.
    static let recent: (lifetime: TimeInterval, count: Int) = (3600, 10)

    private struct Entry: Codable {
        var id: String
        var at: Date
        var said: String
        var answered: String
        /// Not saved: they hold what was typed.
        var steps: [CompletedStep] = []
        enum CodingKeys: CodingKey { case id, at, said, answered }
    }
    private struct Contents: Codable {
        var facts: [String] = []
        var recent: [Entry] = []
    }

    private let lock = NSLock()
    private let file: URL?
    private var contents = Contents()
    /// Off: nothing is learned or told to the model. What is already known is kept.
    private var learning = true

    public init(file: URL? = nil) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Contents.self, from: data) {
            contents = saved
        }
    }

    public var isLearning: Bool {
        get { lock.withLock { learning } }
        set { lock.withLock { learning = newValue } }
    }

    /// Everything known about the user, oldest first.
    public var facts: [String] { lock.withLock { contents.facts } }

    /// What the model is told: nothing while learning is off.
    var told: [String] { lock.withLock { learning ? contents.facts : [] } }

    /// Keeps a fact. Returns why not when it was refused.
    @discardableResult
    public func remember(_ fact: String) -> String? {
        let line = String(fact.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(Self.maxLength))
        guard !line.isEmpty else { return "nothing to remember" }
        guard !Self.isSecret(line) else { return "passwords, codes and card numbers are never kept" }
        return lock.withLock {
            guard learning else { return "the user turned memory off" }
            contents.facts.removeAll { Self.key($0) == Self.key(line) }
            contents.facts = (contents.facts + [line]).suffix(Self.maxFacts)
            save()
            return nil
        }
    }

    /// Drops one fact, or all of them for "everything". Returns why not when nothing matched.
    @discardableResult
    public func forget(_ fact: String) -> String? {
        let key = Self.key(fact)
        return lock.withLock {
            let before = contents.facts.count
            if key == "everything" {
                contents = Contents()
            } else {
                contents.facts.removeAll { Self.key($0) == key }
            }
            save()
            return contents.facts.count < before || key == "everything" ? nil : "no such fact; copy its text exactly"
        }
    }

    /// Forgets the recent instructions, not the facts.
    public func clearRecent() {
        lock.withLock {
            contents.recent = []
            save()
        }
    }

    /// Keeps a finished instruction. The same `id` again, after a correction, replaces it.
    func finished(_ exchange: Exchange, id: String, at now: Date) {
        lock.withLock {
            let entry = Entry(id: id, at: now, said: exchange.said, answered: exchange.answered, steps: exchange.steps)
            contents.recent = (contents.recent.filter { $0.id != id } + [entry]).suffix(Self.recent.count)
            save()
        }
    }

    func earlier(than id: String, at now: Date) -> [Exchange] {
        lock.withLock {
            contents.recent.filter { $0.id != id && now.timeIntervalSince($0.at) < Self.recent.lifetime }
                .map { Exchange(said: $0.said, answered: $0.answered, steps: $0.steps) }
        }
    }

    private static func key(_ fact: String) -> String {
        fact.lowercased().withoutArabicMarks.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    /// The prompt forbids these too; this holds when the model slips.
    private static func isSecret(_ fact: String) -> Bool {
        let words = " \(key(fact)) "
        let named = ["password", "passcode", "pin", "cvv", "otp", "كلمة السر", "كلمة المرور", "الرقم السري"]
        if named.contains(where: { words.contains(" \($0.withoutArabicMarks) ") }) { return true }
        // A card number, however it is grouped. Phone numbers are shorter.
        return fact.replacingOccurrences(of: "[ -]", with: "", options: .regularExpression)
            .range(of: "[0-9]{13,19}", options: .regularExpression) != nil
    }

    /// Called with the lock held.
    private func save() {
        guard let file, let data = try? JSONEncoder().encode(contents) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
