import XCTest
@testable import Stardive

final class SpeechPipelineTests: XCTestCase {
    func testOnlyErrorsThatComeAtOnceAndInARowMeanSpeechIsBroken() {
        var streak = SpeechPipeline.FailureStreak()
        XCTAssertEqual((0..<5).map { _ in streak.add(after: 0.1) }, [false, false, false, false, true])
        streak = .init()
        for _ in 0..<20 { XCTAssertFalse(streak.add(after: 5)) }
        for _ in 0..<4 { XCTAssertFalse(streak.add(after: 0.1)) }
        XCTAssertFalse(streak.add(after: 5))
        XCTAssertFalse(streak.add(after: 0.1))
        for _ in 0..<3 { XCTAssertFalse(streak.add(after: 0.1)) }
        streak.reset()
        XCTAssertFalse(streak.add(after: 0.1))
    }
}
