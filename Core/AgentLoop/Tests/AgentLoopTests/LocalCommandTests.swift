// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import XCTest
@testable import AgentLoop

final class LocalCommandTests: XCTestCase {
    func testArabicCommands() {
        for text in ["ارجع إلى الشاشة الرئيسية.", "ارجع للرئيسية"] { XCTAssertEqual(LocalCommand(utterance: text), .home, text) }
        for text in ["توقف", "توقّف!", "إلغاء", "الغاء الآن", "خلاص"] { XCTAssertEqual(LocalCommand(utterance: text), .stop, text) }
        XCTAssertEqual(LocalCommand(utterance: "الشاشة الرئيسية"), .home)
        XCTAssertEqual(LocalCommand(utterance: "مرر لأسفل"), .scrollDown)
        XCTAssertEqual(LocalCommand(utterance: "اصعد"), .scrollUp)
        XCTAssertNil(LocalCommand(utterance: "أوقف المؤقت"))
        XCTAssertNil(LocalCommand(utterance: "إلغاء الاشتراك"))
    }

    func testCameraCommands() {
        for heard in ["Open your eyes.", "open your eye", "افتح عيونك", "Look at this.", "look", "Okay, turn on the camera", "شوف هذا", "أنظر إلى هذا"] {
            XCTAssertEqual(CameraCommand(utterance: heard), .on, heard)
        }
        for heard in ["Close your eyes!", "turn the camera off please", "أغلق الكاميرا"] {
            XCTAssertEqual(CameraCommand(utterance: heard), .off, heard)
        }
        for heard in ["open the camera", "look at this page and sum it up", "look for a pharmacy", "stop"] {
            XCTAssertNil(CameraCommand(utterance: heard), heard)
        }
        XCTAssertEqual(CameraCommand(utterance: "Open the camera.", inFront: true), .on)
    }

    func testStopCommands() {
        for utterance in ["stop", "Stop.", "STOP!", "cancel", "Cancel that", "never mind", "Nevermind.", "stop it", "Okay, stop please", "stop stop stop"] {
            XCTAssertEqual(LocalCommand(utterance: utterance), .stop, utterance)
        }
    }

    func testNavigationCommands() {
        XCTAssertEqual(LocalCommand(utterance: "Go home."), .home)
        XCTAssertEqual(LocalCommand(utterance: "home"), .home)
        XCTAssertEqual(LocalCommand(utterance: "Please go home now"), .home)
        XCTAssertEqual(LocalCommand(utterance: "Scroll down."), .scrollDown)
        XCTAssertEqual(LocalCommand(utterance: "scroll up, please"), .scrollUp)
    }

    func testACommandInsideALongerInstructionIsNotLocal() {
        for utterance in ["stop the timer", "cancel my alarm for tomorrow", "scroll down and tap Save", "go home and open Maps",
                          "open the Home app", "don't stop", "go back", "back", "please", ""] {
            XCTAssertNil(LocalCommand(utterance: utterance), utterance)
        }
    }
}
