// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import XCTest
import StardiveProtocol
@testable import ActionModels

final class RetryingActionModelTests: XCTestCase {
    private let request = ModelRequest(instruction: "x", observation: Observation(jpeg: nil, width: 440, height: 956, elements: []))
    private let reply: [ModelEvent] = [.action(.tap(element: 1)), .finished(ModelTiming(firstTokenMs: 1, firstActionMs: 2, totalMs: 3))]
    private let empty = ActionModelError.badReply("the model's answer was empty")

    func testAnEmptyAnswerIsAskedAgain() async throws {
        let model = FakeModel(.fail([], empty), .events(reply))
        let events = try await collect(RetryingActionModel(model))
        XCTAssertEqual(events, reply)
        XCTAssertEqual(model.calls, 2)
    }

    func testAnAnswerIsNotAskedAgain() async throws {
        let model = FakeModel(.events(reply))
        let events = try await collect(RetryingActionModel(model))
        XCTAssertEqual(events, reply)
        XCTAssertEqual(model.calls, 1)
    }

    func testEmptyAnswersBeyondTheRetriesFail() async {
        let model = FakeModel(.fail([], empty))
        await assertThrows(RetryingActionModel(model, retries: 2), empty)
        XCTAssertEqual(model.calls, 3)
    }

    func testOtherFailuresAreNotRetried() async {
        for error in [ActionModelError.rateLimited(retryAfter: 5, message: "slow down"), .timedOut(seconds: 10), .network("offline")] {
            let model = FakeModel(.fail([], error), .events(reply))
            await assertThrows(RetryingActionModel(model), error)
            XCTAssertEqual(model.calls, 1, "\(error)")
        }
    }

    func testAShortOutageIsWaitedOutOnce() async throws {
        for error in [ActionModelError.network("lost"), .http(status: 529, message: "Overloaded"), .rateLimited(retryAfter: nil, message: "slow down")] {
            let model = FakeModel(.fail([], error), .events(reply))
            let events = try await collect(RetryingActionModel(model, retriesOutages: true, pause: .zero))
            XCTAssertEqual(events, reply, "\(error)")
        }
        for error in [ActionModelError.http(status: 401, message: "invalid x-api-key"), .timedOut(seconds: 10), .rateLimited(retryAfter: 60, message: "slow down")] {
            let model = FakeModel(.fail([], error), .events(reply))
            await assertThrows(RetryingActionModel(model, retriesOutages: true, pause: .zero), error)
            XCTAssertEqual(model.calls, 1, "\(error)")
        }
        let acted = FakeModel(.fail([.action(.tap(element: 1))], ActionModelError.network("lost")), .events(reply))
        await assertThrows(RetryingActionModel(acted, retriesOutages: true, pause: .zero), .network("lost"))
        XCTAssertEqual(acted.calls, 1, "the action may already have run")
    }

    func testFailuresSayWhatToDo() {
        XCTAssertEqual(ActionModelError.http(status: 400, message: "Your credit balance is too low to access the Claude API.").errorDescription,
                       "Your AI credit has run out. Add credit in the service’s console.")
        XCTAssertEqual(ActionModelError.http(status: 401, message: "invalid x-api-key").errorDescription, "The AI service refused your API key. Check it in Settings.")
        XCTAssertEqual(ActionModelError.http(status: 401, message: "invalid x-api-key").technical, "HTTP 401: invalid x-api-key")
    }

    func testAFailureAfterAnActionIsNotRetried() async {
        // The action may already have run on the phone.
        let model = FakeModel(.fail([.action(.tap(element: 1))], empty), .events(reply))
        await assertThrows(RetryingActionModel(model), empty)
        XCTAssertEqual(model.calls, 1)
    }

    func testItKeepsTheWrappedModelsName() {
        XCTAssertEqual(RetryingActionModel(FakeModel(.events(reply), name: "inkling-2-small")).name, "inkling-2-small")
    }

    private func collect(_ model: RetryingActionModel) async throws -> [ModelEvent] {
        var events: [ModelEvent] = []
        for try await event in model.actions(for: request) { events.append(event) }
        return events
    }

    private func assertThrows(_ model: RetryingActionModel, _ expected: ActionModelError, line: UInt = #line) async {
        do {
            _ = try await collect(model)
            XCTFail("expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? ActionModelError, expected, line: line)
        }
    }
}
