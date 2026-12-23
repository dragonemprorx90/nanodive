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

    func testArabicSpellingDoesNotHideAnEcho() {
        XCTAssertNil(EchoFilter.clean("تم ضبط المنبه الى الساعه", spoken: "تمّ ضبط المنبّه إلى الساعه السابعة"))
        XCTAssertEqual(EchoFilter.clean("إلغاء", spoken: "تمّ ضبط المنبّه"), "إلغاء")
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

    func testEmojiAreNotSpoken() {
        XCTAssertEqual(VoiceServer.sentences("Ali wrote: see you ❤️ at 7 😊"), ["Ali wrote: see you  at 7"])
        XCTAssertEqual(VoiceServer.sentences("👍🏽👨‍👩‍👧"), [])
    }

    func testALongSentenceIsSpokenInParts() {
        let short = "Ali, Sara and your brother wrote to you."
        XCTAssertEqual(VoiceServer.sentences(short), [short])
        let long = "You have six new messages: Ali asks if you are coming tonight, Sara sent three photos from the trip, your brother wants the car keys back before nine, and the bank sent a code."
        let parts = VoiceServer.sentences(long)
        XCTAssertEqual(parts.joined(separator: " "), long)
        XCTAssertEqual(parts.first, "You have six new messages: Ali asks if you are coming tonight,")
        let endless = String(repeating: "word ", count: 60).trimmingCharacters(in: .whitespaces)
        XCTAssertEqual(VoiceServer.sentences(endless), [endless], "nowhere to cut")
    }
}
