import XCTest
@testable import Stardive

final class QuickCommandsTests: XCTestCase {
    func testKeepsEachCommandOnceOnOneLine() {
        var commands = QuickCommands(rawValue: "")
        XCTAssertEqual(commands.all, [])
        commands.add("open Maps")
        commands.add("read my\nlast message ")
        commands.add("open Maps")
        commands.add(" \n")
        XCTAssertEqual(commands.all, ["open Maps", "read my last message"])
        XCTAssertEqual(QuickCommands(rawValue: commands.rawValue), commands)
        commands.remove("open Maps")
        XCTAssertEqual(commands.all, ["read my last message"])
    }
}
