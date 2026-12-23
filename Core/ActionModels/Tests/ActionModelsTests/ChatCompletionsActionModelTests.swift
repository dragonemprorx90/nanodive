// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import XCTest
import StardiveProtocol
@testable import ActionModels

final class ChatCompletionsActionModelTests: XCTestCase {
    private let key = "sk-test-0123456789abcdef"

    private func model(coordinates: ModelCoordinates = .points, sendsScreenshot: Bool = true, extraBody: [String: JSONValue] = [:]) -> ChatCompletionsActionModel {
        ChatCompletionsActionModel(.init(
            endpoint: URL(string: "https://example.test/v1/chat/completions")!,
            apiKey: key,
            model: "test-model",
            name: "test",
            extraBody: extraBody,
            timeout: 12,
            sendsScreenshot: sendsScreenshot,
            coordinates: coordinates
        ), session: StubURLProtocol.session())
    }

    private let screen = Observation(
        jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]),
        width: 440,
        height: 956,
        elements: [
            ScreenElement(index: 1, kind: "Key", label: "7", identifier: "Seven", x: 16, y: 678, width: 96, height: 48),
            ScreenElement(index: 2, kind: "Button", label: "", identifier: "SidebarButton", x: 24, y: 66, width: 36, height: 36),
            ScreenElement(index: 3, kind: "Cell", label: "Say \"hi\"\nnow", x: 0, y: 100, width: 440, height: 50),
            ScreenElement(index: 4, kind: "Other", label: "", x: 0, y: 0, width: 10, height: 10),
        ],
        appBundleID: "com.apple.calculator",
        keyboardVisible: true
    )

    private func body(of request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
    }

    // MARK: - Request

    func testRecommendedUsesMeasuredRoutesAndLeavesEffortUnset() throws {
        for (preset, order) in [
            (ActionPreset.deepSeek, ["modal/fast", "fireworks/ultrafast", "particle-ai/us/fast"]),
            (.terra, ["openai/fast", "openai"])
        ] {
            let model = ChatCompletionsActionModel.openRouterModel(id: preset.rawValue, apiKey: key, routing: .recommended)
            let json = try body(of: model.makeURLRequest(for: .init(instruction: "Open Calculator", observation: screen)))
            let provider = try XCTUnwrap(json["provider"] as? [String: Any])
            XCTAssertEqual(provider["order"] as? [String], order)
            XCTAssertEqual(provider["allow_fallbacks"] as? Bool, false)
            XCTAssertNil(provider["sort"])
            XCTAssertNil(json["reasoning"])
            XCTAssertNil(json["service_tier"])
        }
        let other = ChatCompletionsActionModel.openRouterModel(id: "example/vision", apiKey: key, routing: .recommended)
        XCTAssertEqual(other.configuration.extraBody["provider"], ["sort": "latency", "allow_fallbacks": true])
    }

    func testUltraFastAndExplicitEndpointAreMutuallyExclusive() throws {
        let request = ModelRequest(instruction: "Open Calculator", observation: screen)
        let model = ChatCompletionsActionModel.openRouterModel(
            id: ActionPreset.deepSeek.rawValue, apiKey: key, routing: .ultrafast, effort: "low")
        let json = try body(of: model.makeURLRequest(for: request))
        XCTAssertEqual(json["service_tier"] as? String, "ultrafast")
        XCTAssertEqual(json["reasoning"] as? [String: String], ["effort": "low"])
        let provider = try XCTUnwrap(json["provider"] as? [String: Any])
        XCTAssertEqual(provider["sort"] as? String, "latency")
        XCTAssertEqual(provider["allow_fallbacks"] as? Bool, true)
        XCTAssertNil(provider["order"])

        let pinned = ChatCompletionsActionModel.openRouterModel(
            id: ActionPreset.deepSeek.rawValue, apiKey: key, routing: .ultrafast, effort: "none", providerTag: "modal/fast")
        let pinnedJSON = try body(of: pinned.makeURLRequest(for: request))
        XCTAssertNil(pinnedJSON["service_tier"])
        XCTAssertEqual(pinnedJSON["reasoning"] as? [String: String], ["effort": "none"])
        let route = try XCTUnwrap(pinnedJSON["provider"] as? [String: Any])
        XCTAssertEqual(route["order"] as? [String], ["modal/fast"])
        XCTAssertEqual(route["allow_fallbacks"] as? Bool, false)
        XCTAssertNil(route["sort"])
    }

    func testCatalogAndRecommendedModelsRouteBySelectedPreference() throws {
        for id in ActionPreset.allCases.map(\.rawValue) + ["example/vision"] {
            for (routing, sort) in [(OpenRouterRouting.latency, "latency"), (.throughput, "throughput"), (.price, "price")] {
                let model = ChatCompletionsActionModel.openRouterModel(id: id, apiKey: key, routing: routing)
                let request = try model.makeURLRequest(for: .init(instruction: "Open Calendar", observation: screen))
                let json = try body(of: request)
                XCTAssertEqual(json["model"] as? String, id)
                XCTAssertEqual(json["stream"] as? Bool, true)
                let provider = try XCTUnwrap(json["provider"] as? [String: Any])
                XCTAssertEqual(provider["sort"] as? String, sort)
                XCTAssertEqual(provider["allow_fallbacks"] as? Bool, true)
                XCTAssertNil(provider["order"])
                XCTAssertTrue(model.configuration.sendsScreenshot)
                XCTAssertEqual(model.configuration.coordinates, id == "google/gemini-3.5-flash" ? .normalized1000 : .points)
            }
        }
    }

    func testOpenRouterPresetsStreamVisionWithModelSpecificCoordinates() throws {
        let presets: [(ChatCompletionsActionModel, String, ModelCoordinates)] = [
            (.deepSeekFlash(apiKey: key), "deepseek/deepseek-v4.1-flash-1214", .points),
            (.terraFast(apiKey: key), "openai/gpt-6.1-terra", .points),
            (.geminiFlash(apiKey: key), "google/gemini-3.5-flash", .normalized1000),
            (.opus(apiKey: key), "anthropic/claude-opus-5.5", .points),
        ]
        for (preset, id, coordinates) in presets {
            let request = try preset.makeURLRequest(for: .init(instruction: "Open Calendar", observation: screen))
            XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(key)")
            XCTAssertEqual(preset.configuration.coordinates, coordinates)
            let json = try body(of: request)
            XCTAssertEqual(json["model"] as? String, id)
            XCTAssertEqual(json["stream"] as? Bool, true)
            let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
            let parts = try XCTUnwrap(messages.last?["content"] as? [[String: Any]])
            XCTAssertEqual(parts.last?["type"] as? String, "image_url")
        }
    }

    func testRequestShape() throws {
        let request = try model(extraBody: ["max_tokens": 2000, "stream_options": ["include_usage": true], "stream": false])
            .makeURLRequest(for: ModelRequest(instruction: "Work out 7 times 8", observation: screen))
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://example.test/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer \(key)")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/event-stream")
        XCTAssertEqual(request.timeoutInterval, 12)

        let body = try body(of: request)
        XCTAssertEqual(body["model"] as? String, "test-model")
        XCTAssertEqual(body["stream"] as? Bool, false, "an extra key replaces the default")
        XCTAssertEqual(body["max_tokens"] as? Int, 2000)
        XCTAssertEqual((body["stream_options"] as? [String: Any])?["include_usage"] as? Bool, true)

        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0]["role"] as? String, "system")
        XCTAssertEqual(messages[0]["content"] as? String, ActionPrompt.system())
        XCTAssertEqual(messages[1]["role"] as? String, "user")
        let parts = try XCTUnwrap(messages[1]["content"] as? [[String: Any]])
        XCTAssertEqual(parts[0]["type"] as? String, "text")
        XCTAssertEqual(parts[0]["text"] as? String, ActionPrompt.userText(for: ModelRequest(instruction: "Work out 7 times 8", observation: screen)))
        XCTAssertEqual(parts[1]["type"] as? String, "image_url")
        XCTAssertEqual((parts[1]["image_url"] as? [String: Any])?["url"] as? String, "data:image/jpeg;base64,/9j/2Q==")
    }

    func testCameraPhotoFollowsTheScreenshot() throws {
        var look = screen
        XCTAssertFalse(ActionPrompt.userText(for: .init(instruction: "x", observation: look)).contains("Camera:"))
        look.camera = Data([1, 2, 3])
        let request = ModelRequest(instruction: "What is this?", observation: look)
        XCTAssertTrue(ActionPrompt.userText(for: request).contains("Camera:"))

        let messages = try XCTUnwrap(body(of: model().makeURLRequest(for: request))["messages"] as? [[String: Any]])
        let parts = try XCTUnwrap(messages[1]["content"] as? [[String: Any]])
        XCTAssertEqual(parts.map { $0["type"] as? String }, ["text", "image_url", "image_url"])
        XCTAssertEqual((parts[2]["image_url"] as? [String: Any])?["url"] as? String, "data:image/jpeg;base64,AQID")

        let claudeMessages = try XCTUnwrap(body(of: claude().makeURLRequest(for: request))["messages"] as? [[String: Any]])
        let content = try XCTUnwrap(claudeMessages[0]["content"] as? [[String: Any]])
        XCTAssertEqual(content.map { $0["type"] as? String }, ["image", "image", "text"])
        XCTAssertEqual((content[1]["source"] as? [String: Any])?["data"] as? String, "AQID")
    }

    func testEarlierExchangesComeBeforeTheInstruction() {
        let text = ActionPrompt.userText(for: .init(instruction: "and tomorrow?", observation: screen, earlier: [.init(said: "weather", answered: "Sunny")]))
        XCTAssertTrue(text.hasPrefix("Earlier instructions"))
        XCTAssertTrue(text.contains("- \"weather\" -> \"Sunny\"\nInstruction: and tomorrow?\n"))

        let chat = Exchange(said: "open my father's chat", answered: "Opened", steps: [
            .init(action: .type(text: "\u{628}\u{627}\u{628}\u{627}")), .init(action: .tap(element: 4), target: "Dad"),
        ])
        let asked = ActionPrompt.userText(for: .init(instruction: "why Arabic?", observation: screen, earlier: [chat, chat, chat, chat]))
        XCTAssertTrue(asked.contains("-> \"Opened\"\n    type \"\u{628}\u{627}\u{628}\u{627}\" -> ok\n    tap 4 (Dad) -> ok\nInstruction: why Arabic?"), asked)
        XCTAssertEqual(asked.components(separatedBy: "tap 4").count - 1, 3, "only the latest three with their steps")
    }

    func testWithoutScreenshotTheUserContentIsText() throws {
        let request = ModelRequest(instruction: "Go home", observation: screen)
        let screenshotOff = try XCTUnwrap(body(of: model(sendsScreenshot: false).makeURLRequest(for: request))["messages"] as? [[String: Any]])
        XCTAssertEqual(screenshotOff[1]["content"] as? String, ActionPrompt.userText(for: request))

        var noImage = request
        noImage.observation.jpeg = nil
        let imageMissing = try XCTUnwrap(body(of: model().makeURLRequest(for: noImage))["messages"] as? [[String: Any]])
        XCTAssertEqual(imageMissing[1]["content"] as? String, ActionPrompt.userText(for: noImage))
    }

    func testUserText() {
        let request = ModelRequest(instruction: "Work out 7 times 8\nno, 7 times 9", observation: screen, history: [
            CompletedStep(action: .tap(element: 37), target: "7"),
            CompletedStep(action: .tap(element: 40)),
            CompletedStep(action: .tapPoint(x: 376, y: 870), target: "unlabelled key", outcome: "the screen did not change"),
        ])
        XCTAssertEqual(ActionPrompt.userText(for: request), """
        Instruction: Work out 7 times 8
        no, 7 times 9
        Steps already taken:
        tap 37 (7) -> ok
        tap 40 -> ok
        tap_xy 376 870 (unlabelled key) -> the screen did not change
        Screen: 440x956 points, app com.apple.calculator, keyboard up
        Elements:
        1 Key "7" at 64,702
        2 Button "SidebarButton" at 42,84
        3 Cell "Say \\"hi\\" now" at 220,125
        4 Other at 5,5
        """)
    }

    func testUserTextWithoutHistoryOrElements() {
        let request = ModelRequest(instruction: "Go home", observation: Observation(jpeg: nil, width: 440, height: 956, elements: []))
        XCTAssertEqual(ActionPrompt.userText(for: request), """
        Instruction: Go home
        Steps already taken: none
        Screen: 440x956 points
        Elements: none
        """)
    }

    func testButtonHintsKeepNumberAndPositionAndDistinguishComposeFromAdd() {
        let observation = Observation(jpeg: nil, width: 440, height: 956, elements: [
            ScreenElement(index: 1, kind: "Button", label: "add", x: 396, y: 116, width: 44, height: 44),
            ScreenElement(index: 2, kind: "Button", label: "Compose post", identifier: "ComposeButton",
                          x: 375, y: 808, width: 56, height: 56),
        ])
        let text = ActionPrompt.userText(for: ModelRequest(instruction: "Create a new post", observation: observation))
        XCTAssertTrue(text.contains(#"1 Button "add" at 418,138 [top right]"#))
        XCTAssertTrue(text.contains(#"2 Button "Compose post" at 403,836 [bottom right]"#))
        XCTAssertTrue(text.contains("ComposeButton"))
        XCTAssertTrue(ActionPrompt.system().contains("Compose post"))
    }

    func testNormalizedCoordinatesInThePrompt() {
        let request = ModelRequest(instruction: "Work out 7 times 8", observation: screen, history: [
            CompletedStep(action: .tapPoint(x: 376, y: 870)),
        ])
        let text = ActionPrompt.userText(for: request, coordinates: .normalized1000)
        XCTAssertTrue(text.contains("tap_xy 855 910 -> ok"), text)
        XCTAssertTrue(text.contains("Screen: positions 0-1000 across and down, app com.apple.calculator"), text)
        XCTAssertTrue(text.contains(#"1 Key "7" at 145,734"#), text)
        XCTAssertTrue(ActionPrompt.system(coordinates: .normalized1000).contains("tap_xy <x> <y>          tap a point, 0-1000 across and 0-1000 down the screen"))
        XCTAssertTrue(ActionPrompt.system().contains("tap a point in screen points (not 0-1000)"))
    }

    func testCalculatorFixtureNumbering() throws {
        let text = ActionPrompt.userText(for: ModelRequest(instruction: "Work out 7 times 8", observation: try FixtureScreens.calculator()))
        XCTAssertTrue(text.contains(#"37 Key "7" at 64,702"#), text)
        XCTAssertTrue(text.contains(#"38 Key "8" at 168,702"#), text)
        XCTAssertTrue(text.contains(#"40 Key "Multiply" at 376,702"#), text)
        XCTAssertTrue(text.contains(#"51 Key "Point" at 272,870"#), text)
        XCTAssertFalse(text.contains("Equals"), "the equals key is missing from the fixture's element list")
    }

    func testDescriptionsNeverShowTheKey() {
        let configuration = model().configuration
        var dumped = ""
        dump(configuration, to: &dumped)
        for text in [String(describing: configuration), String(reflecting: configuration), "\(configuration)", dumped] {
            XCTAssertFalse(text.contains("0123456789"), text)
            XCTAssertTrue(text.contains("test-model"), text)
        }
    }

    // MARK: - Response

    func testStreamsActionsAndConvertsNormalizedPoints() async throws {
        StubURLProtocol.script(.init(chunks: [
            RecordedStreamTests.stream([#"{"choices":[{"delta":{"content":"tap 1\ntap_xy 855 "}}]}"#]),
            RecordedStreamTests.stream([#"{"choices":[{"delta":{"content":"910\n"},"finish_reason":"stop"}]}"#, "[DONE]"]),
        ]))
        var events: [ModelEvent] = []
        for try await event in model(coordinates: .normalized1000).actions(for: ModelRequest(instruction: "x", observation: screen)) {
            events.append(event)
        }
        XCTAssertEqual(RecordedStreamTests.actions(in: events), [.tap(element: 1), .tapPoint(x: 376, y: 870)])
        XCTAssertNotNil(RecordedStreamTests.timing(in: events))
    }

    // MARK: - Claude

    private func claude(_ model: ClaudeModel = .opus) -> ChatCompletionsActionModel {
        ChatCompletionsActionModel(ChatCompletionsActionModel.claude(model, apiKey: key).configuration, session: StubURLProtocol.session())
    }

    func testClaudeRequestShape() throws {
        let request = try claude().makeURLRequest(for: .init(instruction: "Open Calculator", observation: screen))
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), key)
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")
        let json = try body(of: request)
        XCTAssertEqual(json["model"] as? String, "claude-opus-5-6")
        XCTAssertEqual(json["fallbacks"] as? String, "default")
        XCTAssertEqual(json["output_config"] as? [String: String], ["effort": "low"])
        XCTAssertEqual((json["system"] as? [[String: Any]])?.first?["text"] as? String, ActionPrompt.system())
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        let parts = try XCTUnwrap(messages[0]["content"] as? [[String: Any]])
        XCTAssertEqual(parts.map { $0["type"] as? String }, ["image", "text"])
        XCTAssertEqual((parts[0]["source"] as? [String: String])?["media_type"], "image/jpeg")

        let haiku = try claude(.haiku).makeURLRequest(for: .init(instruction: "x", observation: screen))
        XCTAssertNil(haiku.value(forHTTPHeaderField: "anthropic-beta"))
        XCTAssertNil(try body(of: haiku)["fallbacks"], "Haiku rejects a fallback list")
    }

    func testReplyStyleIsAddedToTheSystemPrompt() throws {
        var configuration = ChatCompletionsActionModel.claude(.opus, apiKey: key).configuration
        configuration.replyStyle = ActionPrompt.spokenStyle
        let request = try ChatCompletionsActionModel(configuration).makeURLRequest(for: .init(instruction: "x", observation: screen))
        let system = (try body(of: request)["system"] as? [[String: Any]])?.first?["text"] as? String
        XCTAssertEqual(system, ActionPrompt.system() + ActionPrompt.spokenStyle)
    }

    func testClaudeStream() async throws {
        StubURLProtocol.script(.init(chunks: [RecordedStreamTests.stream([
            #"{"type":"message_start","message":{"id":"msg_1","type":"message","usage":{"input_tokens":100,"cache_read_input_tokens":900,"output_tokens":1}}}"#,
            #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}"#,
            #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"abc"}}"#,
            #"{"type":"ping"}"#,
            #"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"tap 1\ntap_xy 376 "}}"#,
            #"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"870"}}"#,
            #"{"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":12}}"#,
            #"{"type":"message_stop"}"#,
        ])]))
        var events: [ModelEvent] = []
        for try await event in claude().actions(for: .init(instruction: "x", observation: screen)) { events.append(event) }
        XCTAssertEqual(RecordedStreamTests.actions(in: events), [.tap(element: 1), .tapPoint(x: 376, y: 870)])
        XCTAssertEqual(RecordedStreamTests.timing(in: events)?.promptTokens, 1000)
        XCTAssertEqual(RecordedStreamTests.timing(in: events)?.cacheReads, 900)
        XCTAssertEqual(RecordedStreamTests.timing(in: events)?.completionTokens, 12)
    }

    func testClaudeCostCountsCachedTokensAtTheirOwnPrice() {
        let timing = ModelTiming(firstTokenMs: 0, firstActionMs: 0, totalMs: 0, promptTokens: 1_600_000, completionTokens: 100_000, cacheReads: 500_000, cacheWrites: 100_000)
        XCTAssertEqual(ClaudeModel.opus.cost(of: timing), 4 + 0.5 + 0.1 + 2, accuracy: 1e-9)
        XCTAssertEqual(ClaudeModel.sonnet.cost(of: timing), 2 + 0.25 + 0.05 + 1, accuracy: 1e-9)
        XCTAssertEqual(ClaudeModel.haiku.cost(of: timing), 0.1 + 0.0125 + 0.005 + 0.05, accuracy: 1e-9)
    }

    func testClaudeStreamFailures() async {
        let cases: [(String, ActionModelError)] = [
            (#"{"type":"message_delta","delta":{"stop_reason":"refusal"}}"#, .badReply("Claude declined this request")),
            (#"{"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#, .badReply("the token limit (max_tokens) ended the reply before any action")),
            (#"{"type":"error","error":{"type":"rate_limit_error","message":"slow down"}}"#, .rateLimited(retryAfter: nil, message: "slow down")),
            (#"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#, .badReply("the endpoint reported an error in the stream: Overloaded")),
        ]
        for (payload, expected) in cases {
            StubURLProtocol.script(.init(chunks: [RecordedStreamTests.stream([payload])]))
            let error = await failure(of: claude())
            XCTAssertEqual(error as? ActionModelError, expected)
        }
    }

    func testRateLimitCarriesRetryAfterAndMessage() async {
        StubURLProtocol.script(.init(status: 429, headers: ["Retry-After": "7"], chunks: [
            Data(#"{"message":"Requests per minute limit exceeded","type":"too_many_requests_error"}"#.utf8),
        ]))
        let error = await failure(of: model())
        XCTAssertEqual(error as? ActionModelError, .rateLimited(retryAfter: 7, message: "Requests per minute limit exceeded"))
        XCTAssertEqual((error as? ActionModelError)?.status, 429)
    }

    func testHTTPErrorsCarryStatusAndServerMessage() async {
        StubURLProtocol.script(.init(status: 400, chunks: [Data(#"{"error":{"message":"bad field","type":"invalid_request_error"}}"#.utf8)]))
        let badRequest = await failure(of: model())
        XCTAssertEqual(badRequest as? ActionModelError, .http(status: 400, message: "bad field"))

        StubURLProtocol.script(.init(status: 502, chunks: [Data("upstream exploded\n".utf8)]))
        let gateway = await failure(of: model())
        XCTAssertEqual(gateway as? ActionModelError, .http(status: 502, message: "upstream exploded"))

        StubURLProtocol.script(.init(status: 503))
        let unavailable = await failure(of: model())
        XCTAssertEqual(unavailable as? ActionModelError, .http(status: 503, message: "service unavailable"))
    }

    func testServerEchoOfTheKeyIsRedacted() async {
        StubURLProtocol.script(.init(status: 401, chunks: [
            Data(#"{"error":{"message":"Incorrect API key provided: sk-test-****cdef. Full: sk-test-0123456789abcdef"}}"#.utf8),
        ]))
        let error = await failure(of: model())
        XCTAssertEqual(error as? ActionModelError, .http(status: 401, message: "Incorrect API key provided: [key]****[key]. Full: [key]"))
    }

    func testTimeoutAndNetworkFailures() async {
        StubURLProtocol.script(.init(error: URLError(.timedOut)))
        let timeout = await failure(of: model())
        XCTAssertEqual(timeout as? ActionModelError, .timedOut(seconds: 12))

        StubURLProtocol.script(.init(error: URLError(.notConnectedToInternet)))
        let offline = await failure(of: model())
        guard case .network = offline as? ActionModelError else { return XCTFail("expected a network error, got \(String(describing: offline))") }
    }

    func testCancellingTheConsumerCancelsTheRequest() async throws {
        let stopped = expectation(description: "request stopped")
        StubURLProtocol.script(.init(
            chunks: [RecordedStreamTests.stream([#"{"choices":[{"delta":{"content":"tap 1\n"}}]}"#])],
            finishes: false
        ), onStop: { stopped.fulfill() })
        let firstAction = expectation(description: "first action")
        let model = model()
        let consumer = Task {
            for try await event in model.actions(for: ModelRequest(instruction: "x", observation: screen)) {
                if case .action = event { firstAction.fulfill() }
            }
        }
        await fulfillment(of: [firstAction], timeout: 5)
        consumer.cancel()
        await fulfillment(of: [stopped], timeout: 5)
    }

    func testModelCoordinatesConversion() {
        let normalized = ModelCoordinates.normalized1000
        XCTAssertEqual(normalized.toScreen(.tapPoint(x: 855, y: 910), width: 440, height: 956), .tapPoint(x: 376, y: 870))
        XCTAssertEqual(normalized.fromScreen(.tapPoint(x: 376, y: 870), width: 440, height: 956), .tapPoint(x: 855, y: 910))
        XCTAssertEqual(normalized.toScreen(.tap(element: 3), width: 440, height: 956), .tap(element: 3))
        XCTAssertEqual(ModelCoordinates.points.toScreen(.tapPoint(x: 855, y: 910), width: 440, height: 956), .tapPoint(x: 855, y: 910))
    }

    func testNormalizedOutOfRangeTapsAreNotRoundedBackOntoScreen() {
        let normalized = ModelCoordinates.normalized1000
        let action = normalized.toScreen(.tapPoint(x: 1001, y: -0.1), width: 440, height: 956)
        guard case .tapPoint(let x, let y) = action else { return XCTFail("Expected a point tap") }
        XCTAssertGreaterThan(x, 440)
        XCTAssertLessThan(y, 0)
        XCTAssertEqual(normalized.toScreen(.tapPoint(x: 905, y: 144), width: 440, height: 956),
                       .tapPoint(x: 398, y: 138))
    }

    private func failure(of model: ChatCompletionsActionModel) async -> Error? {
        do {
            for try await _ in model.actions(for: ModelRequest(instruction: "x", observation: screen)) {}
            return nil
        } catch {
            return error
        }
    }
}
