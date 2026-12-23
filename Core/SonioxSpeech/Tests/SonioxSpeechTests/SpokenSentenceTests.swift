import SonioxSpeech
import XCTest

final class SpokenSentenceTests: XCTestCase {
    private func sentence(_ parts: [(String, Bool)]) -> String {
        var sentence = SpokenSentence()
        for (text, closing) in parts { _ = sentence.hear(text, closing: closing) }
        return sentence.text
    }

    func testWordsSurviveARecogniserThatStartsOver() {
        XCTAssertEqual(sentence([("Musa open", false), ("Musa open YouTube", true), ("and", false), ("and play some music", false)]),
                       "Musa open YouTube and play some music")
        XCTAssertEqual(sentence([("Musa open YouTube and look for", false), ("cooking", false), ("cooking videos", false)]),
                       "Musa open YouTube and look for cooking videos")
        XCTAssertEqual(sentence([("open Maps", true), ("", true)]), "open Maps", "an empty last result")
        XCTAssertEqual(sentence([("open Maps", true), ("open Maps now", true)]), "open Maps now", "the same part, longer")
        var restarted = SpokenSentence()
        _ = restarted.hear("send my brother")
        restarted.startOver()
        XCTAssertFalse(restarted.hear(""))
        XCTAssertTrue(restarted.hear("a message"))
        XCTAssertEqual(restarted.text, "send my brother a message")
    }

    func testCorrectionsReplaceWords() {
        XCTAssertEqual(sentence([("Moose", false), ("Musa", false), ("Musa hope in", false), ("Musa open Maps", false)]), "Musa open Maps")
        XCTAssertEqual(sentence([("I scream for you", false), ("Ice cream for you", false)]), "Ice cream for you")
    }

    func testASentenceEndsWithSilenceNotWithSlowText() {
        XCTAssertFalse(SpokenSentence.isOver("open YouTube", unchanged: 1.5, quiet: 0.1), "still talking")
        XCTAssertTrue(SpokenSentence.isOver("open YouTube", unchanged: 0.7, quiet: 0.8))
        XCTAssertFalse(SpokenSentence.isOver("open YouTube and", unchanged: 1.2, quiet: 1.2))
        XCTAssertFalse(SpokenSentence.isOver("open YouTube and look for the last video I watched", unchanged: 0.9, quiet: 0.9))
        XCTAssertTrue(SpokenSentence.isOver("open YouTube", unchanged: 2.5, quiet: 0), "a noisy room")
    }

    func testTheMeterHearsAVoiceOverTheRoom() {
        var meter = VoiceMeter()
        for _ in 0..<40 { meter.add(level: 0.004, seconds: 0.05) }
        XCTAssertGreaterThan(meter.quiet, 1.8, "a fan is not a voice")
        // Syllables with gaps between them, for ten seconds.
        for step in 0..<200 {
            meter.add(level: step % 5 == 4 ? 0.004 : 0.06, seconds: 0.05)
            XCTAssertLessThan(meter.quiet, 0.2)
        }
        for _ in 0..<20 { meter.add(level: 0.004, seconds: 0.05) }
        XCTAssertEqual(meter.quiet, 1, accuracy: 0.06)
    }
}
