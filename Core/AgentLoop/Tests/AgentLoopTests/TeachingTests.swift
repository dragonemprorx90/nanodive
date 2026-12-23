import StardiveProtocol
import XCTest
@testable import AgentLoop

/// Teaching it how something is done, in words or by doing it.
final class TeachingTests: XCTestCase {
    func testItLearnsFromWhatTheUserDoesAndTouchesNothing() async {
        let h = Harness(manualClock: true), lesson = "order coffee: 1 open Maps 2 tap Search"
        // It first wants to repeat what it saw, then claims to be done; neither counts.
        h.model.reply(.open(app: "Maps"), .done(summary: "Ordered"))
        h.model.reply(.done(summary: "Learned"))
        h.model.reply(.learn(lesson: lesson), .done(summary: "Learned how to order coffee"))
        h.model.reply(.done(summary: "Coffee ordered"))

        await h.say("Let me show you how to order coffee")
        await h.clock.advanceSleeper(by: 0.5)
        await h.say("I always use Maps")
        h.phone.screen = Screens.maps
        await eventually("the second screen") { h.phone.looks.count >= 2 }
        await h.clock.advanceSleeper(by: 0.5)
        await eventually("a third look") { h.phone.looks.count >= 3 }
        await h.clock.advanceSleeper(by: 0)
        XCTAssertEqual(h.model.requests.count, 0, "watching asks the model nothing")

        await h.say("Done.")
        await h.status("learned") { $0.phase == .done }
        XCTAssertEqual(h.phone.started.values, [])
        let request = h.model.requests.values[0]
        XCTAssertEqual(request.instruction, "Learn how to order coffee, as I just showed you")
        XCTAssertTrue(request.shown?.contains("Screen 2, app com.apple.Maps") == true, request.shown ?? "nothing")
        XCTAssertTrue(request.shown?.contains("I always use Maps") == true)
        XCTAssertFalse(request.shown?.contains("Screen 3") == true)
        XCTAssertTrue(h.statuses.values.contains { $0.memoryNote == "Learned: \(lesson)" })

        // Next time it is told what it learned.
        h.clock.advance(by: 60)
        await h.backToListening()
        await h.say("Order coffee")
        await eventually("the next request") { h.model.requests.count == 4 }
        XCTAssertEqual(h.model.requests.values[3].taught, [lesson])
        XCTAssertNil(h.model.requests.values[3].shown)
    }

    func testNothingShownOrCancelledLearnsNothing() async {
        let h = Harness(manualClock: true)
        await h.say("Watch me")
        await h.clock.advanceSleeper(by: 0.5)
        await h.say("That's it")
        await h.status("a failure") { $0.phase == .error }
        await h.say("watch me")
        await h.say("never mind")
        await h.status("stopped") { $0.label == "Stopped" }
        XCTAssertEqual(h.model.requests.count, 0)

        let memory = LongMemory()
        memory.isLearning = false
        let off = Harness { $0.memory = memory }
        await off.say("watch me")
        await off.backToListening()
        XCTAssertTrue(off.statusLines.contains { $0.contains("Learn about me") })
        XCTAssertEqual(off.phone.looks.count, 0)
    }

    func testARefusedLessonDoesNotCountAsLearned() async {
        let h = Harness()
        h.model.reply(.learn(lesson: "no colon here"), .done(summary: "Learned"))
        h.model.reply(.learn(lesson: "Good night: 1 open Clock"), .done(summary: "Learned it"))
        await h.say("When I say good night open the Clock")
        await h.backToListening()
        XCTAssertEqual(h.model.requests.count, 2)
        XCTAssertTrue(h.model.requests.values[1].history[0].outcome.hasPrefix("failed"))
        XCTAssertTrue(h.statusLines.contains("done Done|Learned it"))
        XCTAssertEqual(h.phone.started.values, [])
    }

    func testTeachingInWordsIsNotActedOnBeforeTheSentenceEnds() async {
        let h = Harness { $0.startsWhileSpeaking = true }
        await h.hear("When I say good night open")
        await h.hear("Let me show you how")
        XCTAssertEqual(h.model.requests.count, 0)
    }

    func testWhatAnnouncesShowing() {
        for (said, name) in [
            ("Let me show you how to order coffee", "order coffee"), ("Watch me.", ""), ("watch this", ""), ("I'll show you how I pay the bill", "pay the bill"),
            ("Okay, watch me do it", ""), ("let me show you", ""), ("I want to teach you", ""), ("Can you watch me send a report", "send a report"),
        ] { XCTAssertEqual(Demonstration.announced(in: said), name, said) }
        for said in ["watch the game", "show me how to order coffee", "I want to teach you that good night means silent mode", "let me show you my photos",
                     "watch this video on YouTube", "open the watch app"] {
            XCTAssertNil(Demonstration.announced(in: said), said)
        }
    }

    func testTypingUpdatesAScreenAndPasswordsAreLeftOut() {
        var shown = Demonstration(name: "", startedAt: .now)
        for typed in ["", "Hel", "Hello"] {
            shown.see(Screens.screen(app: "a", Screens.column([("TextField", "To \(typed)", ""), ("SecureTextField", "hunter2", ""), ("Key", "q", ""), ("Button", "Go", "")])))
        }
        XCTAssertEqual(shown.screens, 1)
        XCTAssertFalse(shown.showsSomething)
        XCTAssertTrue(shown.record.contains("To Hello"))
        XCTAssertFalse(shown.record.contains("hunter2"))
        XCTAssertFalse(shown.record.contains("Key"))
    }

    func testLessonsAreKeptReplacedAndForgotten() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/memory.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        // A file from before there were lessons keeps its facts.
        try Data(#"{"facts":["Likes tea"],"recent":[]}"#.utf8).write(to: file)
        let memory = LongMemory(file: file)
        XCTAssertEqual(memory.facts, ["Likes tea"])
        XCTAssertNil(memory.learn("Good night: 1 open Clock"))
        XCTAssertNil(memory.learn("Bank: 1 open the bank app 2 the user enters the passcode 3 pin the chat"))
        XCTAssertNil(memory.learn("good night: 1 open Clock 2 tap +"))
        XCTAssertNotNil(memory.learn("Bank: 1 the passcode is 482913"))
        XCTAssertNotNil(memory.learn("Pay: use 4111 1111 1111 1111"))
        XCTAssertNotNil(memory.learn("Long: " + String(repeating: "x", count: 1000)))
        XCTAssertEqual(LongMemory(file: file).lessons.map { $0.prefix(4) }, ["Bank", "good"])
        XCTAssertNil(memory.forget("Good night"))
        XCTAssertNil(memory.forget("everything"))
        XCTAssertEqual(LongMemory(file: file).lessons, [])
    }
}
