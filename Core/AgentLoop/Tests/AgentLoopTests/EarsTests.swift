import XCTest
@testable import AgentLoop

final class EarsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 0)

    func testListensToEverythingUntilToldToIgnore() {
        var ears = Ears()
        XCTAssertEqual(ears.hear("Open YouTube.", at: now, busy: false), .act("Open YouTube."))
        XCTAssertEqual(ears.hear("Omni, stop.", at: now, busy: false), .act("stop."))
        XCTAssertEqual(ears.hear("What does omni mean?", at: now, busy: false), .act("What does omni mean?"))
        XCTAssertEqual(ears.hear("Ignore my voice while you're playing.", at: now, busy: true), .nowIgnoring)
        for noise in ["Stop.", "Pass me the salt.", "Oh my, open the door.", "Only open YouTube later.", "Omnibus tickets are cheap."] {
            XCTAssertEqual(ears.hear(noise, at: now, busy: true), .ignored, noise)
            XCTAssertNil(ears.hear(partial: noise, at: now), noise)
        }
        for (said, meant) in [("Omni, open YouTube.", "open YouTube."), ("OmniOpen YouTube", "Open YouTube"), ("Omni-play chess.", "play chess."),
                              ("Hey Omni stop", "stop"), ("I said no. Omny, what time is it?", "what time is it?"),
                              ("OmniDive, open Maps", "open Maps"), ("أومني، افتح يوتيوب", "افتح يوتيوب"), ("يا اومني توقف", "توقف")] {
            XCTAssertEqual(ears.hear(said, at: now, busy: true), .act(meant), said)
            XCTAssertEqual(ears.hear(partial: said, at: now), meant)
            XCTAssertTrue(ears.onlyWhenCalled)
        }
    }

    func testAnswersToMusa() {
        var ears = Ears(onlyWhenCalled: true)
        for (said, meant) in [("Musa, open YouTube.", "open YouTube."), ("Moosa open Maps", "open Maps"), ("Hey Mousa, stop", "stop"),
                              ("Moussa, open Musa's chat", "open Musa's chat"), ("MusaOpen YouTube", "Open YouTube"),
                              ("موسى، افتح يوتيوب", "افتح يوتيوب"), ("يا موسى توقف", "توقف")] {
            XCTAssertEqual(ears.hear(said, at: now, busy: true), .act(meant), said)
        }
        for noise in ["Musa's car is here.", "The museum is open.", "Play some music."] {
            XCTAssertEqual(ears.hear(noise, at: now, busy: true), .ignored, noise)
        }
        ears = Ears()
        for fine in ["Open Musa's chat", "Call Musa"] { XCTAssertEqual(ears.hear(fine, at: now, busy: false), .act(fine)) }
        XCTAssertEqual(ears.hear("Only listen when I say Musa", at: now, busy: false), .nowIgnoring)
    }

    func testTheBareNameOpensTheNextSentence() {
        var ears = Ears(onlyWhenCalled: true)
        XCTAssertEqual(ears.hear("Omni.", at: now, busy: false), .called)
        XCTAssertEqual(ears.hear("Open YouTube", at: now + 5, busy: false), .act("Open YouTube"))
        XCTAssertEqual(ears.hear("Open Maps", at: now + 6, busy: false), .ignored)
        XCTAssertEqual(ears.hear("Omni", at: now, busy: false), .called)
        XCTAssertEqual(ears.hear("Open Maps", at: now + 9, busy: false), .ignored)
    }

    func testIgnoringEndsWithTheTaskOrWhenAsked() {
        var ears = Ears()
        XCTAssertEqual(ears.hear("Ignore my voice", at: now, busy: true), .nowIgnoring)
        XCTAssertTrue(ears.taskEnded())
        XCTAssertFalse(ears.onlyWhenCalled)

        XCTAssertEqual(ears.hear("Ignore my voice until I call you", at: now, busy: false), .nowIgnoring)
        XCTAssertFalse(ears.taskEnded(), "asked for with no task running, it lasts")
        XCTAssertEqual(ears.hear("listen to me", at: now, busy: false), .ignored)
        XCTAssertEqual(ears.hear("Omni, listen to me now", at: now, busy: false), .nowListening)
        XCTAssertFalse(ears.onlyWhenCalled)

        XCTAssertEqual(ears.hear("تجاهل صوتي وانت تلعب", at: now, busy: false), .nowIgnoring)
        XCTAssertEqual(ears.hear("اومني اسمعني", at: now, busy: false), .nowListening)
        var setting = Ears(onlyWhenCalled: true)
        XCTAssertFalse(setting.taskEnded(), "the setting outlives a task")
    }

    func testAnInstructionThatAlsoAsksToBeIgnoredIsStillCarriedOut() {
        var ears = Ears()
        let both = "Play this chess game and ignore my voice while you're playing"
        XCTAssertEqual(ears.hear(both, at: now, busy: false), .act(both))
        XCTAssertTrue(ears.onlyWhenCalled)
        XCTAssertTrue(ears.taskEnded())
        for fine in ["Don't ignore me tomorrow, set an alarm", "Text Sam that I ignored the call", "Listen to music"] {
            XCTAssertEqual(ears.hear(fine, at: now, busy: false), .act(fine))
            XCTAssertFalse(ears.onlyWhenCalled, fine)
        }
    }
}
