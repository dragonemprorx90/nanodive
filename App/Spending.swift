import Foundation

/// What Claude cost today and this month, by the app's own count. Kept on this iPhone.
struct Spending {
    private static let lock = NSLock()
    private let defaults: UserDefaults
    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    func add(_ dollars: Double, on date: Date = .now) {
        Self.lock.withLock {
            for period in Period.allCases {
                defaults.set([period.name(date): (kept(period, on: date) + dollars)], forKey: period.rawValue)
            }
        }
    }

    func total(_ period: Period, on date: Date = .now) -> Double { Self.lock.withLock { kept(period, on: date) } }

    /// Only the current period is kept; a new day or month starts at zero.
    private func kept(_ period: Period, on date: Date) -> Double {
        (defaults.dictionary(forKey: period.rawValue)?[period.name(date)] as? Double) ?? 0
    }

    enum Period: String, CaseIterable {
        case day = "claudeCostDay", month = "claudeCostMonth"

        func name(_ date: Date) -> String {
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
            return "\(parts.year ?? 0)-\(parts.month ?? 0)" + (self == .day ? "-\(parts.day ?? 0)" : "")
        }
    }

    static func text(_ dollars: Double) -> String {
        dollars > 0 && dollars < 0.01 ? "under $0.01" : String(format: "$%.2f", dollars)
    }
}
