import XCTest
@testable import SonioxSpeech

final class TalkingOverTests: XCTestCase {
    private let reply = "It is done. Was there ever any doubt? Your alarm is set for seven."

    func testDropsTheAppsOwnWords() {
        for echo in ["It is done.", "was there ever any doubt", "is done was there ever any debt your alarm", "Done.", "It is done. Was there ever any doubt? Your alarm is set for seven."] {
            XCTAssertNil(EchoFilter.clean(echo, spoken: reply), echo)
        }
    }

    func testKeepsTheUsersWords() {
        for command in ["Stop", "stop it", "open YouTube", "set alarm", "No, set it for eight", "توقف", "افتح الواتساب"] {
            XCTAssertEqual(EchoFilter.clean(command, spoken: reply), command)
        }
        XCTAssertEqual(EchoFilter.clean("Was there ever any doubt? open YouTube please", spoken: reply), "open YouTube please")
        XCTAssertEqual(EchoFilter.clean("Stop", spoken: "I will never stop."), "Stop")
        XCTAssertEqual(EchoFilter.clean("It is done", spoken: ""), "It is done")
        XCTAssertNil(EchoFilter.clean(" … ", spoken: reply))
    }

    func testPausesForAVoiceAndResumesAfterNoise() {
        var bargeIn = BargeIn()
        XCTAssertEqual([0.3, 0.3, 0.0, 0.3, 0.3].compactMap { bargeIn.check(level: $0) }, [], "a click is not a voice")
        XCTAssertEqual(bargeIn.check(level: 0.3), .pause)
        for _ in 0..<19 { XCTAssertNil(bargeIn.check(level: 0)) }
        XCTAssertEqual(bargeIn.check(level: 0), .resume)
        XCTAssertGreaterThan(bargeIn.threshold, 0.2)
        for _ in 0..<5 { XCTAssertNil(bargeIn.check(level: 0.2), "the same noise no longer interrupts") }
    }
}
