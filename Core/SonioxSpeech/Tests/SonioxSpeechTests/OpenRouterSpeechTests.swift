// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation
import StardiveProtocol
import XCTest
@testable import SonioxSpeech

final class OpenRouterSpeechTests: XCTestCase {
    private let silence = Data(repeating: 0, count: 16_000)
    private let speech = audio(6_400)

    func testAPauseInsideASentenceDoesNotCutIt() {
        var recorder = CommandAudio()
        XCTAssertEqual(recorder.append(silence + speech + speech + silence + speech + silence + silence).count, 1)
        // One short word is not kept waiting.
        XCTAssertEqual(recorder.append(speech + silence).count, 1)
    }

    func testClipBoundariesAndWAVAcrossOddSizedBuffers() throws {
        var recorder = CommandAudio()
        let input = silence + speech + silence + speech + silence
        var clips: [Data] = []
        for start in stride(from: 0, to: input.count, by: 777) {
            clips += recorder.append(input[start..<min(start + 777, input.count)])
        }
        XCTAssertEqual(clips.count, 2)
        let clip = try XCTUnwrap(clips.first)
        XCTAssertEqual(String(decoding: clip.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: clip[8..<16], as: UTF8.self), "WAVEfmt ")
        XCTAssertEqual(Array(clip[20..<28]), [1, 0, 1, 0, 128, 62, 0, 0])
        XCTAssertEqual(Array(clip[34..<36]), [16, 0])
        XCTAssertEqual(String(decoding: clip[36..<40], as: UTF8.self), "data")
        XCTAssertEqual(clip.dropFirst(44), silence.prefix(12_800) + speech + silence)
        XCTAssertEqual(clips.last?.dropFirst(44), speech + silence)
    }

    func testSilenceClicksAndUnboundedNoiseDoNotProduceCommands() {
        var recorder = CommandAudio()
        XCTAssertTrue(recorder.append(silence + speech.prefix(640) + silence).isEmpty)
        XCTAssertTrue(recorder.append(Data(repeating: 42, count: 32_000 * 31)).isEmpty)
    }

    func testCommandsWorkAgainAfterAnOverlongRecordingWhoseEndIsNeverSent() {
        var recorder = CommandAudio()
        let long = (0..<170).reduce(into: Data()) { all, _ in all += speech.prefix(5_120) + silence.prefix(1_280) }
        XCTAssertGreaterThan(long.count, 32_000 * 30)
        XCTAssertTrue(recorder.append(long + speech + silence + silence).isEmpty)
        XCTAssertEqual(recorder.append(speech + silence).count, 1)
        // A loud fan: too loud to hear a pause in at first, then only the background.
        let fan = Data((0..<32_000 * 31 / 2).flatMap { [UInt8(0x90), $0 % 2 == 0 ? 0x01 : 0xFE] })
        XCTAssertTrue(recorder.append(fan).isEmpty)
        XCTAssertEqual(recorder.append(speech + fan.prefix(32_000)).count, 1)
    }

    func testAnOverlongRecordingIsReportedOnceAndTheNextCommandWorks() async throws {
        let server = try XCTUnwrap(VoiceServer(link: "http://secret@server.example:8772"))
        let recognizer = OpenRouterSpeechRecognizer(server: server, session: TranscriptionStub.session(drops: 1))
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        for _ in 0..<170 { recognizer.append(pcm16: speech.prefix(5_120) + silence.prefix(1_280)) }
        recognizer.append(pcm16: silence + silence)
        recognizer.append(pcm16: speech + silence)
        try await eventually { recorder.utterances == ["Go home"] }
        XCTAssertEqual(recorder.events.filter { $0 == .tooLong }.count, 1)
        XCTAssertEqual(recorder.failures, [])
        await recognizer.stop()
    }

    func testOwnServerIsAskedAgainAfterADroppedConnection() async throws {
        let server = try XCTUnwrap(VoiceServer(link: "http://secret@server.example:8772"))
        let recognizer = OpenRouterSpeechRecognizer(server: server, session: TranscriptionStub.session(drops: 2))
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + silence)
        try await eventually { recorder.utterances == ["Go home"] }
        XCTAssertEqual(TranscriptionStub.requests.count, 3)
        XCTAssertEqual(recorder.failures, [])
        await recognizer.stop()
    }

    /// A recognizer on the user's own server that answers with `replies` in turn; nil is a dropped connection.
    private func ownServer(_ replies: [String?]) async throws -> (OpenRouterSpeechRecognizer, EventRecorder) {
        let server = try XCTUnwrap(VoiceServer(link: "http://secret@server.example:8772"))
        let recognizer = OpenRouterSpeechRecognizer(server: server, session: TranscriptionStub.session(replies: replies))
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        return (recognizer, recorder)
    }

    func testOwnServerHearsWhileTheUserStillSpeaks() async throws {
        let (recognizer, recorder) = try await ownServer(["Open YouTube an.", "Open YouTube and play chess.", "Go home."])
        let second = speech + speech + speech + speech + speech
        recognizer.append(pcm16: second)
        try await eventually { recorder.partials == ["Open YouTube"] }
        XCTAssertEqual(recorder.utterances, [], "the sentence is not over")
        recognizer.append(pcm16: speech + Data(count: 8_000))
        try await eventually { recorder.partials.last == "Open YouTube and play chess." }
        XCTAssertEqual(recorder.utterances, [], "the user may only be pausing")
        recognizer.append(pcm16: Data(count: 20_000))
        try await eventually { recorder.utterances == ["Open YouTube and play chess."] }
        XCTAssertEqual(TranscriptionStub.requests.count, 2, "the text from the start of the pause is the final one")
        recognizer.append(pcm16: speech + silence + silence)
        try await eventually { recorder.utterances.last == "Go home." }
        await recognizer.stop()
    }

    func testWordsAfterAPauseReplaceWhatWasHeardBeforeIt() async throws {
        let (recognizer, recorder) = try await ownServer(["Send it.", "Send it tomorrow."])
        recognizer.append(pcm16: speech + speech + Data(count: 8_000))
        try await eventually { recorder.partials == ["Send it."] }
        recognizer.append(pcm16: speech + silence + silence)
        try await eventually { !recorder.utterances.isEmpty }
        XCTAssertEqual(recorder.utterances, ["Send it tomorrow."])
        await recognizer.stop()
    }

    func testAFailedOrEmptyEarlyRequestNeverLosesASentence() async throws {
        // The connection drops at the pause: the whole is sent once more.
        var (recognizer, recorder) = try await ownServer([nil, "Go home."])
        recognizer.append(pcm16: speech + Data(count: 8_000))
        try await eventually { TranscriptionStub.requests.count == 1 }
        recognizer.append(pcm16: silence + silence)
        try await eventually { recorder.utterances == ["Go home."] }
        XCTAssertEqual(recorder.partials, [])
        await recognizer.stop()
        // A task that started from the first words must learn that the sentence is over.
        (recognizer, recorder) = try await ownServer(["Open Maps now.", ""])
        recognizer.append(pcm16: speech + speech + speech + speech + speech)
        try await eventually { recorder.partials == ["Open Maps"] }
        recognizer.append(pcm16: speech + silence + silence)
        try await eventually { recorder.utterances == ["Open Maps"] }
        XCTAssertEqual(recorder.failures, [])
        await recognizer.stop()
    }

    func testOneSentenceTheServerFailsOnDoesNotEndTheSession() async throws {
        let (recognizer, recorder) = try await ownServer(["503", "Go home."])
        recognizer.append(pcm16: speech + silence + silence)
        try await eventually { recorder.events.count == 1 }
        XCTAssertEqual(recorder.events, [.missed("Your voice server failed (HTTP 503).")])
        recognizer.append(pcm16: speech + silence + silence)
        try await eventually { recorder.utterances == ["Go home."] }
        XCTAssertEqual(recorder.failures, [])
        await recognizer.stop()
    }

    func testScribeModelsSendPCMAndCommitOnlyOnce() async throws {
        for model in [OpenRouterSpeechRecognizer.Model.scribeRealtime, .scribeLive] {
            let service = FakeSoniox { socket, _ in socket.reply(#"{"message_type":"session_started"}"#) }
            let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: model, session: .shared,
                                                        makeSocket: { service.makeSocket($0) })
            let recorder = EventRecorder(recognizer.events)
            try await recognizer.start(sampleRate: 16_000)
            let socket = try XCTUnwrap(service.sockets.first)
            XCTAssertEqual(socket.request.url?.host, "openrouter.ai")
            XCTAssertEqual(socket.request.url?.path, "/api/alpha/realtime")
            let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(socket.request.url), resolvingAgainstBaseURL: false))
            XCTAssertEqual(components.queryItems?.first { $0.name == "model" }?.value, model.rawValue)
            XCTAssertEqual(components.queryItems?.first { $0.name == "commit_strategy" }?.value, "vad")
            XCTAssertEqual(socket.request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
            recognizer.append(pcm16: speech)
            try await eventually { socket.sent.count == 1 }
            let frame = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(socket.sentTexts[0].utf8)) as? [String: Any])
            XCTAssertEqual(frame["audio_base_64"] as? String, speech.base64EncodedString())
            XCTAssertEqual(frame["message_type"] as? String, "input_audio_chunk")
            socket.reply(#"{"message_type":"partial_transcript","text":"Go"}"#)
            socket.reply(#"{"message_type":"committed_transcript","text":" Go home "}"#)
            socket.reply(#"{"message_type":"committed_transcript_with_timestamps","text":"Go home"}"#)
            socket.reply(#"{"message_type":"committed_transcript","text":" "}"#)
            socket.reply(#"{"message_type":"auth_error","error":"sensitive contents"}"#)
            try await eventually { recorder.finished }
            XCTAssertEqual(recorder.partials, ["Go"])
            XCTAssertEqual(recorder.utterances, ["Go home"])
            XCTAssertEqual(recorder.failures.count, 1)
            XCTAssertFalse(recorder.failures[0].contains("sensitive contents"))
            XCTAssertTrue(socket.isClosed)
        }
    }

    func testDeniedLiveAccessExplainsNonLiveAlternative() async throws {
        let service = FakeSoniox { socket, _ in
            socket.disconnect(.init(httpStatus: 403, description: "Denied"))
        }
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: .scribeLive, session: .shared,
                                                    makeSocket: { service.makeSocket($0) })
        do {
            try await recognizer.start(sampleRate: 16_000)
            XCTFail("Unexpected successful handshake")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("Realtime access"))
        }
        XCTAssertTrue(try XCTUnwrap(service.sockets.first).isClosed)
    }

    func testFileModelsUseTranscriptionRequestsAndSkipEmptyResults() async throws {
        for model in OpenRouterSpeechRecognizer.Model.allCases where !model.isLive {
            let session = TranscriptionStub.session()
            let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: model, session: session,
                                                        makeSocket: { _ in fatalError("Unexpected live connection") })
            let recorder = EventRecorder(recognizer.events)
            try await recognizer.start(sampleRate: 16_000)
            recognizer.append(pcm16: speech + silence + speech + silence + speech + silence)
            try await eventually { recorder.finished }
            XCTAssertEqual(recorder.utterances, ["Go home"])
            XCTAssertTrue(recorder.partials.isEmpty)
            XCTAssertEqual(recorder.failures.count, 1)
            XCTAssertTrue(recorder.failures[0].contains("429"))
            let requests = TranscriptionStub.requests
            XCTAssertEqual(requests.count, 3)
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/audio/transcriptions")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test")
            let stream = try XCTUnwrap(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
            stream.open()
            defer { stream.close() }
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: stream) as? [String: Any])
            XCTAssertEqual(body["model"] as? String, model.rawValue)
            let input = try XCTUnwrap(body["input_audio"] as? [String: String])
            XCTAssertEqual(input["format"], "wav")
            let decoded = try XCTUnwrap(Data(base64Encoded: XCTUnwrap(input["data"])))
            XCTAssertEqual(decoded.dropFirst(44), speech + silence)
        }
    }

    func testVoiceServerLink() {
        XCTAssertNotNil(VoiceServer(link: "http://secret@server.example:8772"))
        for bad in ["", "secret", "server.example:8772", "http://server.example:8772", "ftp://secret@server.example",
                    "http://secret@", "http://a:b@server.example", "http://secret@server.example/other"] {
            XCTAssertNil(VoiceServer(link: bad), bad)
        }
    }

    func testOwnServerGetsTheClipAndTheKeyOnlyInTheHeader() async throws {
        var server = try XCTUnwrap(VoiceServer(link: "http://secret@server.example:8772/"))
        server.language = "en"
        let recognizer = OpenRouterSpeechRecognizer(server: server, session: TranscriptionStub.session())
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + silence + speech + silence + speech + silence)
        try await eventually { recorder.finished }
        XCTAssertEqual(recorder.utterances, ["Go home"])
        XCTAssertEqual(recorder.failures, ["Your voice server failed (HTTP 429)."])
        let request = try XCTUnwrap(TranscriptionStub.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "http://server.example:8772/hear")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Speech-Language"), "en")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
    }

    func testStopWhileWaitingForTranscriptCancelsRequest() async throws {
        let session = TranscriptionStub.session(hang: true)
        let recognizer = OpenRouterSpeechRecognizer(apiKey: "test", model: .nova, session: session,
                                                    makeSocket: { _ in fatalError("Unexpected live connection") })
        let recorder = EventRecorder(recognizer.events)
        try await recognizer.start(sampleRate: 16_000)
        recognizer.append(pcm16: speech + silence)
        try await eventually { !TranscriptionStub.requests.isEmpty }
        await recognizer.stop()
        recognizer.append(pcm16: speech + silence)
        try await eventually { recorder.finished && TranscriptionStub.cancelled }
        XCTAssertEqual(TranscriptionStub.requests.count, 1)
        XCTAssertEqual(recorder.events, [])
    }
}

private final class TranscriptionStub: URLProtocol {
    private static let lock = NSLock()
    private static var received: [URLRequest] = []
    private static var hang = false
    private static var drops = 0
    private static var stopped = false
    private static var replies: [String?]?

    static var requests: [URLRequest] { lock.withLock { received } }
    static var cancelled: Bool { lock.withLock { stopped } }

    static func session(hang: Bool = false, drops: Int = 0, replies: [String?]? = nil) -> URLSession {
        lock.withLock {
            received = []
            stopped = false
            self.hang = hang
            self.drops = drops
            self.replies = replies
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Self.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let index = Self.lock.withLock {
            Self.received.append(request)
            return Self.hang ? 0 : Self.received.count
        }
        guard index != 0 else { return }
        if let replies = Self.lock.withLock({ Self.replies }) {
            guard index <= replies.count, let text = replies[index - 1] else {
                client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
                return
            }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: text == "503" ? 503 : 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(#"{"text":"\#(text)"}"#.utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let drops = Self.lock.withLock { Self.drops }
        if index <= drops {
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: drops == 0 && index == 3 ? 429 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body = drops == 0 && index == 1 ? #"{"text":" "}"# : #"{"text":" Go home "}"#
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() { Self.lock.withLock { Self.stopped = true } }
}
