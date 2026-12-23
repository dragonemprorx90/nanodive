import Foundation
import StardiveProtocol
import XCTest
@testable import AgentLoop

final class LongMemoryTests: XCTestCase {
    func testFactsAndRecentRequestsSurviveARestart() {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/memory.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let now = Date()
        let first = LongMemory(file: file)
        first.remember("Prefers Waze for directions")
        first.finished(Exchange(said: "what's the weather", answered: "Sunny"), id: "a 1", at: now)

        let second = LongMemory(file: file)
        XCTAssertEqual(second.facts, ["Prefers Waze for directions"])
        XCTAssertEqual(second.earlier(than: "b 1", at: now.addingTimeInterval(3500)), [Exchange(said: "what's the weather", answered: "Sunny")])
        XCTAssertEqual(second.earlier(than: "b 1", at: now.addingTimeInterval(3700)), [])
        second.clearRecent()
        XCTAssertEqual(LongMemory(file: file).earlier(than: "b 1", at: now), [])
        XCTAssertEqual(LongMemory(file: file).facts, ["Prefers Waze for directions"])
    }

    func testAFactIsKeptOnceAndForgottenByItsText() {
        let memory = LongMemory()
        memory.remember("Ali is his brother")
        memory.remember("Likes tea")
        memory.remember("ali is his brother.")
        XCTAssertEqual(memory.facts, ["Likes tea", "ali is his brother."])
        XCTAssertNotNil(memory.forget("Likes coffee"))
        XCTAssertNil(memory.forget("likes tea"))
        XCTAssertEqual(memory.facts, ["ali is his brother."])
        XCTAssertNil(memory.forget("everything"))
        XCTAssertEqual(memory.facts, [])
    }

    func testTheOldestFactGoesWhenFull() {
        let memory = LongMemory()
        for number in 0...LongMemory.maxFacts { memory.remember("Fact \(number)") }
        XCTAssertEqual(memory.facts.count, LongMemory.maxFacts)
        XCTAssertEqual(memory.facts.first, "Fact 1")
    }

    func testSecretsAreRefused() {
        let memory = LongMemory()
        for secret in ["His password is tiger", "The PIN is 1234", "Card 4111 1111 1111 1111", "كلمة السر هي نمر"] {
            XCTAssertNotNil(memory.remember(secret), secret)
        }
        memory.remember("Mum's number is 050 123 4567")
        memory.remember("Likes pineapple")
        XCTAssertEqual(memory.facts, ["Mum's number is 050 123 4567", "Likes pineapple"])
    }

    func testTurnedOffItLearnsAndTellsNothingButKeepsWhatItKnows() {
        let memory = LongMemory()
        memory.remember("Likes tea")
        memory.isLearning = false
        XCTAssertNotNil(memory.remember("Likes coffee"))
        XCTAssertEqual(memory.told, [])
        XCTAssertEqual(memory.facts, ["Likes tea"])
    }

    func testNothingIsTouchedOnAScreenThatCouldNotBeRead() {
        var look = Observation(jpeg: Data(), width: 414, height: 896, elements: [])
        look.unreadable = true
        for action: Action in [.tap(element: 1), .tapPoint(x: 10, y: 10), .type(text: "a"), .enter] { XCTAssertNotNil(look.problem(with: action)) }
        for action: Action in [.home, .open(app: "Maps"), .wait(seconds: 1)] { XCTAssertNil(look.problem(with: action)) }
    }

    func testTheLoopLearnsAndTellsTheModelNextTime() async {
        let h = Harness()
        h.model.reply(.remember(fact: "Prefers Waze"), .done(summary: "Noted"))
        h.model.reply(.done(summary: "Opened Waze"))
        await h.say("remember I prefer waze")
        await h.backToListening()
        h.clock.advance(by: 60)
        await h.say("take me home")
        await h.backToListening(2)
        XCTAssertEqual(h.model.requests.values.map(\.known), [[], ["Prefers Waze"]])
        XCTAssertEqual(h.phone.performed.values, [])
    }
}
