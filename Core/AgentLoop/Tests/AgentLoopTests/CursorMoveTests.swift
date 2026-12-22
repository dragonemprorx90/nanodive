import StardiveProtocol
import XCTest

final class CursorMoveTests: XCTestCase {
    func testCursorGoesWhereTheActionHappens() {
        let button = ScreenElement(index: 3, kind: "Button", label: "Send", identifier: "", x: 300, y: 800, width: 40, height: 20)
        let screen = Observation(jpeg: nil, width: 400, height: 900, elements: [button])
        XCTAssertEqual(CursorMove(.tap(element: 3), on: screen)?.to.x, 320)
        XCTAssertEqual(CursorMove(.tap(element: 3), on: screen)?.to.y, 810)
        XCTAssertNil(CursorMove(.tap(element: 9), on: screen))
        XCTAssertNil(CursorMove(.type(text: "hi"), on: screen))
        let up = CursorMove(.swipe(.up), on: screen)
        XCTAssertEqual(up?.from?.y, 630)
        XCTAssertEqual(up?.to.y, 270)
        XCTAssertNil(CursorMove(.home, on: Observation(jpeg: nil, width: 0, height: 0, elements: [])))
    }
}
