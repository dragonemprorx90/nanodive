import CoreGraphics
import Foundation
import ImageIO
import StardiveProtocol

/// A screenshot shrunk to a grid of colours, to tell where two looks differ.
struct ScreenPicture: Equatable {
    /// About 17 points a cell on a phone, so a chess square covers several.
    static let columns = 24, rows = 52
    private static let threshold = 14
    private var pixels: [UInt8]

    init?(_ look: Observation) {
        guard let jpeg = look.jpeg, let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        pixels = [UInt8](repeating: 0, count: Self.columns * Self.rows * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: Self.columns, height: Self.rows, bitsPerComponent: 8,
                                          bytesPerRow: Self.columns * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.columns, height: Self.rows))
            return true
        }
        guard drawn else { return nil }
    }

    func differs(from other: Self, at cell: Int) -> Bool {
        (0..<3).contains { abs(Int(pixels[cell * 4 + $0]) - Int(other.pixels[cell * 4 + $0])) > Self.threshold }
    }

    mutating func copy(_ cell: Int, from other: Self) {
        for index in cell * 4..<cell * 4 + 4 { pixels[index] = other.pixels[index] }
    }

    /// Whether the two show the same around a point of a screen of `size`.
    func matches(_ other: Self, x: Double, y: Double, on size: Observation) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let column = Int(x / size.width * Double(Self.columns)), row = Int(y / size.height * Double(Self.rows))
        for r in max(0, row - 1)...max(0, min(Self.rows - 1, row + 1)) {
            for c in max(0, column - 1)...max(0, min(Self.columns - 1, column + 1)) where differs(from: other, at: r * Self.columns + c) {
                return false
            }
        }
        return true
    }
}

/// Tells, without a model, when a screen being watched has changed for good.
///
/// Compared are pictures, not element lists: a game board often lists nothing. A place that keeps
/// changing, such as a running clock, an advert or the assistant's own window, never counts, and
/// neither does the status bar. A change counts once two looks in a row show it, so a piece still
/// sliding does not. Without pictures, the element lists are compared, digits left out.
struct ScreenWatch {
    private var start: Observation?
    private var startPicture: ScreenPicture?
    private var last: ScreenPicture?
    /// For each cell, one bit per look, newest lowest: whether it had just changed.
    private var history = [UInt8](repeating: 0, count: ScreenPicture.columns * ScreenPicture.rows)
    private static let statusRows = 3

    /// Watches for changes from `look` on. What was learned about restless places is kept.
    mutating func begin(at look: Observation) {
        start = look
        startPicture = ScreenPicture(look)
        last = startPicture
    }

    mutating func changed(_ look: Observation) -> Bool {
        guard let start else { return true }
        if !look.appBundleID.isEmpty, look.appBundleID != start.appBundleID { return true }
        guard let now = ScreenPicture(look), var before = startPicture, let last else {
            guard !look.unreadable, !start.unreadable else { return false }
            return Self.names(look) != Self.names(start)
        }
        let columns = ScreenPicture.columns, cells = Self.statusRows * columns..<history.count
        var moved = [Bool](repeating: false, count: history.count), restless = moved
        for cell in cells {
            moved[cell] = now.differs(from: last, at: cell)
            history[cell] = history[cell] << 1 | (moved[cell] ? 1 : 0)
        }
        // The minutes of a clock change seldom, but right beside its seconds.
        for cell in cells where history[cell].nonzeroBitCount >= 3 {
            let row = cell / columns, column = cell % columns
            for r in max(0, row - 1)...min(ScreenPicture.rows - 1, row + 1) {
                for c in max(0, column - 4)...min(columns - 1, column + 4) { restless[r * columns + c] = true }
            }
        }
        var changes = 0
        for cell in cells {
            if restless[cell] {
                before.copy(cell, from: now)
            } else if !moved[cell], now.differs(from: before, at: cell) {
                changes += 1
            }
        }
        startPicture = before
        self.last = now
        return changes >= 2
    }

    private static func names(_ look: Observation) -> [String] {
        look.elements.map { "\($0.kind) \($0.label.filter { !$0.isNumber })" }
    }
}
