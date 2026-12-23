// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import XCTest
@testable import Stardive

final class ProviderKeyTests: XCTestCase {
    func testKeyInput() {
        XCTAssertEqual(KeyProvider.cleaned("  example-key\n"), "example-key")
        for input in ["", " \n", "two words", "value\r\nHeader: other", "bad\u{0}key"] {
            XCTAssertNil(KeyProvider.cleaned(input))
        }
    }

    func testConnectionRequestsOnlySendTheKeyToItsProvider() throws {
        for (provider, endpoint) in [
            (KeyProvider.openRouter, "https://openrouter.ai/api/v1/key"),
            (.soniox, "https://api.soniox.com/v1/models")
        ] {
            let request = try XCTUnwrap(provider.request(key: "example-key"))
            XCTAssertEqual(request.url?.absoluteString, endpoint)
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer example-key")
        }
    }

    func testClaudeKeyCheck() throws {
        let request = try XCTUnwrap(KeyProvider.claude.request(key: "example-key"))
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/models")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "example-key")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(KeyProvider.claude.result(status: 200, data: Data(#"{"data":[{"id":"claude-opus-5-6"}]}"#.utf8)), .accepted)
        XCTAssertNotEqual(KeyProvider.claude.result(status: 200, data: Data(#"{"data":{"label":"x"}}"#.utf8)), .accepted)
    }

    func testChecksRequireAnAuthenticatedProviderReply() {
        let router = Data(#"{"data":{"label":"example"}}"#.utf8)
        let speech = Data(#"{"models":[{"id":"stt"}]}"#.utf8)
        XCTAssertEqual(KeyProvider.openRouter.result(status: 200, data: router), .accepted)
        XCTAssertEqual(KeyProvider.soniox.result(status: 200, data: speech), .accepted)
        XCTAssertNotEqual(KeyProvider.openRouter.result(status: 200, data: speech), .accepted)
        XCTAssertNotEqual(KeyProvider.soniox.result(status: 200, data: router), .accepted)
        for provider in KeyProvider.allCases {
            XCTAssertNotEqual(provider.result(status: 200, data: Data("Login".utf8)), .accepted)
            for code in [301, 401, 403, 429, 500] {
                let result = provider.result(status: code, data: Data("sensitive response".utf8))
                XCTAssertNotEqual(result, .accepted)
                XCTAssertFalse(result.message.contains("sensitive"))
            }
        }
    }

    func testAServerTestNamesTheAddressButNeverTheKey() {
        let message = KeyProvider.voiceServer.message(for: .offline, key: "https://SECRET@home.example:8443")
        XCTAssertTrue(message.hasSuffix("Tested: https://home.example:8443"), message)
        XCTAssertFalse(message.contains("SECRET"))
        XCTAssertEqual(KeyProvider.claude.message(for: .offline, key: "SECRET"), KeyProvider.Check.offline.message)
    }
}
