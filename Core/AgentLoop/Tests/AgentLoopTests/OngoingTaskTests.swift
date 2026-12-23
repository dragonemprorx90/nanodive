import CoreGraphics
import ImageIO
import StardiveProtocol
import UniformTypeIdentifiers
import XCTest
@testable import AgentLoop

/// A phone showing a drawn chess board as a JPEG, with nothing in the element list but a running clock.
private final class BoardPhone: PhoneControl, @unchecked Sendable {
    private let lock = NSLock()
    private let clock: TestClock
    private var pieces: [Int: Int] // square -> colour
    private var due: [(at: Date, from: Int, to: Int)] = []
    private var broken = 0
    let done = Log<Action>()
    let pictures = Log<Bool>()
    /// How many seconds the opponent takes; nil when it never answers.
    var thinks: Double? = 20
    var clockRuns = true

    init(_ clock: TestClock) {
        self.clock = clock
        pieces = Dictionary(uniqueKeysWithValues: (0..<16).map { ($0, 0) } + (48..<64).map { ($0, 255) })
    }

    static func centre(_ square: Int) -> (x: Double, y: Double) { (26 + Double(square % 8) * 52, 260 + Double(square / 8) * 52) }
    private static func square(x: Double, y: Double) -> Int { Int((y - 234) / 52) * 8 + Int(x / 52) }

    func breakLooks(_ count: Int) { lock.withLock { broken = count } }

    func observe(includeImage: Bool) async throws -> Observation {
        pictures.append(includeImage)
        return try lock.withLock {
            if broken > 0 { broken -= 1; throw FakeFailure("busy") }
            let now = clock.now()
            for move in due where move.at <= now { pieces[move.to] = pieces.removeValue(forKey: move.from) }
            due.removeAll { $0.at <= now }
            let seconds = clockRuns ? Int(now.timeIntervalSince1970) : 0
            let label = ScreenElement(index: 1, kind: "StaticText", label: "\(seconds)", x: 300, y: 180, width: 100, height: 30)
            return Observation(jpeg: includeImage ? draw(seconds) : nil, width: 414, height: 896, elements: [label], appBundleID: "com.chess", capturedAt: now)
        }
    }

    func perform(_ action: Action, decidedFrom observation: Observation) async throws {
        done.append(action)
        guard case .drag(let x, let y, let toX, let toY) = action else { return }
        lock.withLock {
            pieces[Self.square(x: toX, y: toY)] = pieces.removeValue(forKey: Self.square(x: x, y: y))
            if let thinks, let from = (8..<16).first(where: { pieces[$0] == 0 }) { due.append((clock.now() + thinks, from, from + 16)) }
        }
    }

    private func draw(_ seconds: Int) -> Data {
        let context = CGContext(data: nil, width: 414, height: 896, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.translateBy(x: 0, y: 896)
        context.scaleBy(x: 1, y: -1)
        func fill(_ grey: Int, _ rect: CGRect) {
            context.setFillColor(gray: CGFloat(grey) / 255, alpha: 1)
            context.fill(rect)
        }
        fill(40, CGRect(x: 0, y: 0, width: 414, height: 896))
        // The clock: digits as bars that differ from one second to the next.
        for bar in 0..<6 where (seconds >> bar) & 1 == 1 { fill(255, CGRect(x: 300 + bar * 16, y: 180, width: 12, height: 30)) }
        for square in 0..<64 {
            let centre = Self.centre(square)
            fill((square / 8 + square) % 2 == 0 ? 200 : 110, CGRect(x: centre.x - 26, y: centre.y - 26, width: 52, height: 52))
            if let piece = pieces[square] { fill(piece, CGRect(x: centre.x - 14, y: centre.y - 18, width: 28, height: 36)) }
        }
        let data = NSMutableData()
        let file = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(file, context.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.5] as CFDictionary)
        CGImageDestinationFinalize(file)
        return data as Data
    }
}

final class OngoingTaskTests: XCTestCase {
    private func move(_ from: Int, _ to: Int) -> Action {
        let a = BoardPhone.centre(from), b = BoardPhone.centre(to)
        return .drag(x: a.x, y: a.y, toX: b.x, toY: b.y)
    }

    private func start(_ phone: BoardPhone, _ model: FakeModel, _ clock: TestClock, _ set: (inout AgentLoopConfig) -> Void = { _ in }) -> (AgentLoop, Log<AgentStatus>) {
        var config = AgentLoopConfig(startsWhileSpeaking: false)
        set(&config)
        let loop = AgentLoop(phone: phone, model: model, config: config, clock: clock)
        let statuses = Log<AgentStatus>()
        Task { for await status in loop.statuses { statuses.append(status) } }
        return (loop, statuses)
    }

    /// Drawing the board hundreds of times takes real seconds, more on a busy computer.
    private func finished(_ statuses: Log<AgentStatus>) async {
        let deadline = Date().addingTimeInterval(60)
        while !statuses.values.contains(where: { $0.phase == .done || $0.phase == .error }) {
            guard Date() < deadline else { return XCTFail("The task did not end: \(statuses.values.map(\.label))") }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }

    func testPlaysAWholeGameAskingTheModelOncePerTurn() async {
        let clock = TestClock(), phone = BoardPhone(clock), model = FakeModel()
        // 20 moves, 40 actions and watches: more than one ordinary task may take.
        var columns = Array(48..<56)
        for turn in 0..<20 {
            let column = turn % 8, from = columns[column], to = from - 8
            columns[column] = to
            // Slower than two seconds, so the board is checked again before each move.
            model.reply(steps: [.spend(3, on: clock), .emit(move(from, to)), .emit(.watch(what: "the opponent"))])
            // After five seconds it looks whether the answer came at once.
            model.reply(.watch(what: ""))
        }
        model.reply(.say(text: "I won"), .done(summary: "Won"))
        phone.thinks = 20
        let (loop, statuses) = start(phone, model, clock)
        await loop.handle(utterance: "Play this game")
        await finished(statuses)
        XCTAssertEqual(statuses.values.last { $0.phase == .done || $0.phase == .error }, .init(phase: .done, label: "Done", detail: "I won"))
        XCTAssertEqual(phone.done.count, 20)
        XCTAssertEqual(model.requests.count, 41, "the ticking clock never woke it")
        XCTAssertTrue(statuses.values.contains(.init(phase: .acting, label: "Watching", detail: "the opponent")))
        XCTAssertLessThanOrEqual(model.requests.values.map(\.history.count).max()!, 24)
        XCTAssertEqual(model.requests.values[2].history.last?.outcome, "the screen changed")
    }

    func testAnAnswerThatCameAtOnceIsNoticedSoon() async {
        let clock = TestClock(), phone = BoardPhone(clock), model = FakeModel()
        phone.thinks = 0
        model.reply(move(52, 44), .watch(what: "the opponent"))
        model.reply(.done(summary: "Seen"))
        let (loop, statuses) = start(phone, model, clock)
        let began = clock.now()
        await loop.handle(utterance: "Play")
        await finished(statuses)
        XCTAssertLessThan(clock.now().timeIntervalSince(began), 12)
    }

    func testStopsAtTheTimeAndMoneyLimitsAndSaysHowToGoOn() async {
        for (dollars, expected) in [(0.0, "30 minutes"), (0.3, "$1.00 of Claude credit")] {
            let clock = TestClock(), phone = BoardPhone(clock), model = FakeModel()
            phone.thinks = nil
            for _ in 0..<60 { model.reply(.watch(what: "a move")) }
            let (loop, statuses) = start(phone, model, clock) {
                $0.spent = { Double(model.requests.count) * dollars }
                $0.watchInterval = 3
            }
            await loop.handle(utterance: "Play")
            await finished(statuses)
            XCTAssertEqual(statuses.values.last { $0.phase == .error }?.detail, "Paused after \(expected). Say \u{201C}keep going\u{201D} to carry on.")
            XCTAssertLessThan(model.requests.count, 35, "once a minute at most when nothing happens")
            model.reply(.done(summary: "ok"))
            clock.advance(by: 60)
            let before = model.requests.count
            await loop.handle(utterance: "keep going")
            await eventually("the next request") { model.requests.count > before }
            XCTAssertEqual(model.requests.values.last?.earlier.last?.said, "Play")
        }
    }

    func testAQuestionMeanwhileIsAnsweredAndStopEndsIt() async {
        let clock = TestClock(manual: true), phone = BoardPhone(clock), model = FakeModel()
        phone.thinks = nil
        model.reply(.watch(what: "a move"))
        model.reply(.say(text: "Noon"), .watch(what: "a move"))
        let (loop, statuses) = start(phone, model, clock)
        await loop.handle(utterance: "Play this game")
        await eventually("watching") { clock.sleeperCount == 1 }
        await loop.handle(utterance: "What time is it?")
        await eventually("the answer, then watching again") { statuses.values.suffix(2).map(\.label) == ["Answering", "Watching"] }
        XCTAssertEqual(model.requests.values.last?.instruction, "Play this game\nWhat time is it?")
        await loop.handle(utterance: "stop")
        await eventually("stopped") { statuses.values.last?.label == "Stopped" }
        XCTAssertEqual(model.requests.count, 2)
    }

    func testAFewFailedLooksDoNotEndIt() async {
        for (failures, label) in [(4, "Done"), (5, "Phone Error")] {
            let clock = TestClock(manual: true), phone = BoardPhone(clock), model = FakeModel()
            phone.thinks = nil
            model.reply(.watch(what: "a move"))
            model.reply(.done(summary: "Over"))
            let (loop, statuses) = start(phone, model, clock) { $0.recheck = 6 }
            await loop.handle(utterance: "Play")
            await eventually("watching") { clock.sleeperCount == 1 }
            phone.breakLooks(failures)
            for _ in 0..<7 where !statuses.values.contains(where: { $0.phase == .done || $0.phase == .error }) {
                await clock.advanceSleeper(by: 1)
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
            await finished(statuses)
            XCTAssertTrue(statuses.values.contains { $0.label == label }, "\(statuses.values.map(\.label))")
        }
    }

    func testOnAnUnlistedBoardOnlyAChangeUnderTheFingerStopsAMove() async throws {
        let clock = TestClock(), phone = BoardPhone(clock)
        let old = try await phone.observe(includeImage: true)
        clock.advance(by: 3)
        let ticked = try await phone.observe(includeImage: true)
        XCTAssertNotEqual(old.elements, ticked.elements)
        XCTAssertTrue(ticked.stillShows(move(52, 36), from: old))
        try await phone.perform(move(52, 44), decidedFrom: old)
        let moved = try await phone.observe(includeImage: true)
        XCTAssertFalse(moved.stillShows(move(52, 36), from: old))
        XCTAssertTrue(moved.stillShows(move(48, 40), from: old))
    }

    func testSlideToPayWaitsForTheCountdown() {
        let pay = ScreenElement(index: 1, kind: "Other", label: "Slide to pay", x: 20, y: 700, width: 300, height: 60)
        let screen = Observation(jpeg: nil, width: 414, height: 896, elements: [pay])
        XCTAssertNotNil(RiskGate.risk(of: .drag(x: 40, y: 730, toX: 300, toY: 730), in: screen))
        XCTAssertNil(RiskGate.risk(of: .drag(x: 40, y: 200, toX: 300, toY: 200), in: screen))
    }
}
