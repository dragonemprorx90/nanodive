// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation
import StardiveProtocol

public actor OpenRouterSpeechRecognizer: SpeechRecognizing {
    public enum Model: String, CaseIterable, Sendable {
        case scribeLive = "elevenlabs/scribe-v3-live"
        case scribeRealtime = "elevenlabs/scribe-v2-realtime"
        case whisperTurbo = "openai/whisper-large-v3-turbo"
        case transcribeMini = "openai/gpt-4o-mini-transcribe"
        case nova = "deepgram/nova-3"
        case scribe = "elevenlabs/scribe-v2"

        public var isLive: Bool { self == .scribeLive || self == .scribeRealtime }
    }

    enum Failure: LocalizedError {
        case cannotStart, overrun, rejected(Int), invalidReply, disconnected, serverRejected(Int), serverUnreachable

        var errorDescription: String? {
            switch self {
            case .cannotStart: "Start a new speech session with 16 kHz audio."
            case .overrun: "Transcription fell behind. Start a new session."
            case .rejected(403): "OpenRouter denied access. Live speech requires Realtime access. Try a non-live model."
            case .rejected(let code): "OpenRouter transcription failed (HTTP \(code)). Check your key, credits and model access."
            case .invalidReply: "OpenRouter returned an invalid transcription."
            case .serverRejected(401): "Your voice server refused the key. Paste its link again in Settings."
            case .serverRejected(let code): "Your voice server failed (HTTP \(code))."
            case .serverUnreachable: "Your voice server didn’t answer. Check your internet and that the server is on. If its link starts with http://, turn on Tailscale."
            case .disconnected: "OpenRouter speech disconnected. Check your connection and model access."
            }
        }
    }

    public nonisolated let events: AsyncStream<SpeechEvent>
    private let output: AsyncStream<SpeechEvent>.Continuation
    private nonisolated let input: AsyncStream<Data>.Continuation
    private let audio: AsyncStream<Data>
    private let transcription: @Sendable (Data) throws -> URLRequest
    private let live: URLRequest?
    private let usesOwnServer: Bool
    private let makeSocket: @Sendable (URLRequest) -> any SonioxSocket
    private let session: URLSession
    private var socket: (any SonioxSocket)?
    private var workers: [Task<Void, Never>] = []
    private var started = false
    private var stopped = false
    /// The newest request for the words so far; see `listenAhead`.
    private var draft: (text: Task<String?, Never>, voiced: Int, isWhole: Bool)?
    private var draftsRunning = 0
    private var sentence = 0
    private var partial = (text: "", voiced: 0)

    public init(apiKey: String, model: Model) {
        self.init(apiKey: apiKey, model: model, session: URLSession(configuration: .ephemeral),
                  makeSocket: { URLSessionSonioxSocket(request: $0) })
    }

    /// Sends each command to the user's own server, also while it is still being spoken.
    public init(server: VoiceServer) {
        self.init(server: server, session: URLSession(configuration: .ephemeral))
    }

    init(server: VoiceServer, session: URLSession) {
        self.init(live: nil, usesOwnServer: true, session: session,
                  makeSocket: { URLSessionSonioxSocket(request: $0) }, transcription: { server.transcription(of: $0) })
    }

    init(apiKey: String, model: Model, session: URLSession,
         makeSocket: @escaping @Sendable (URLRequest) -> any SonioxSocket) {
        self.init(live: model.isLive ? Self.liveRequest(apiKey: apiKey, model: model) : nil, usesOwnServer: false,
                  session: session, makeSocket: makeSocket,
                  transcription: { try Self.transcriptionRequest($0, apiKey: apiKey, model: model) })
    }

    private init(live: URLRequest?, usesOwnServer: Bool, session: URLSession,
                 makeSocket: @escaping @Sendable (URLRequest) -> any SonioxSocket,
                 transcription: @escaping @Sendable (Data) throws -> URLRequest) {
        self.live = live
        self.usesOwnServer = usesOwnServer
        self.transcription = transcription
        self.session = session
        self.makeSocket = makeSocket
        (events, output) = AsyncStream.makeStream()
        // About 40 seconds: more than one slow transcription may take.
        (audio, input) = AsyncStream.makeStream(bufferingPolicy: .bufferingOldest(1024))
    }

    public func start(sampleRate: Double) async throws {
        guard !started, !stopped, sampleRate == 16_000 else { throw Failure.cannotStart }
        started = true
        if let live {
            let socket = makeSocket(live)
            self.socket = socket
            do {
                let hello = try await Self.message(from: socket)
                guard hello.message_type == "session_started", !stopped else { throw Failure.disconnected }
            } catch {
                stop()
                throw error
            }
            workers.append(Task { [audio] in
                for await data in audio {
                    guard !Task.isCancelled else { return }
                    socket.send(.text(#"{"message_type":"input_audio_chunk","audio_base_64":"\#(data.base64EncodedString())","sample_rate":16000,"commit":false}"#))
                }
            })
            workers.append(Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        let message = try await Self.message(from: socket)
                        await self?.deliver(message)
                    }
                } catch { await self?.fail(error) }
            })
        } else {
            workers.append(Task { [weak self, audio] in
                var recording = CommandAudio()
                do {
                    for await data in audio {
                        try Task.checkCancellation()
                        let wasDiscarding = recording.discarding
                        for clip in recording.append(data) {
                            try await self?.finish(clip, voiced: recording.voicedEver)
                        }
                        await self?.listenAhead(recording)
                        if recording.discarding, !wasDiscarding { await self?.reportTooLong() }
                    }
                } catch { await self?.fail(error) }
            })
        }
    }

    public nonisolated func append(pcm16 audio: Data) {
        guard !audio.isEmpty else { return }
        if case .dropped = input.yield(audio) {
            input.finish()
            Task { await fail(Failure.overrun) }
        }
    }

    public func stop() {
        guard !stopped else { return }
        stopped = true
        input.finish()
        workers.forEach { $0.cancel() }
        workers = []
        socket?.close()
        socket = nil
        output.finish()
    }

    private func reportTooLong() {
        nextSentence()
        if !stopped { output.yield(.tooLong) }
    }

    private func fail(_ error: Error) {
        guard !stopped else { return }
        output.yield(.failed(error.localizedDescription))
        stop()
    }

    private static func liveRequest(apiKey: String, model: Model) -> URLRequest {
        var url = URLComponents(string: "wss://openrouter.ai/api/alpha/realtime")!
        url.queryItems = [
            .init(name: "model", value: model.rawValue),
            .init(name: "audio_format", value: "pcm_16000"),
            .init(name: "commit_strategy", value: "vad"),
            .init(name: "vad_silence_threshold_secs", value: "0.5"),
        ]
        var request = URLRequest(url: url.url!, timeoutInterval: 10)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        return request
    }

    private struct Message: Decodable {
        let message_type: String
        let text: String?
        let error: String?
    }

    private static func message(from socket: any SonioxSocket) async throws -> Message {
        let data: Data
        do {
            switch try await socket.receive() {
            case .text(let text): data = Data(text.utf8)
            case .binary(let bytes): data = bytes
            }
        } catch let error as SonioxSocketError {
            if let code = error.httpStatus { throw Failure.rejected(code) }
            throw Failure.disconnected
        }
        guard let message = try? JSONDecoder().decode(Message.self, from: data) else { throw Failure.invalidReply }
        guard message.error == nil, !message.message_type.hasSuffix("error") else { throw Failure.disconnected }
        return message
    }

    private func deliver(_ message: Message) {
        guard !stopped, let text = message.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
        switch message.message_type {
        case "partial_transcript": output.yield(.partial(text))
        case "committed_transcript": output.yield(.utterance(text))
        default: break
        }
    }

    private static func transcriptionRequest(_ wav: Data, apiKey: String, model: Model) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/audio/transcriptions")!, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model.rawValue, "input_audio": ["format": "wav", "data": wav.base64EncodedString()]
        ])
        return request
    }

    /// Moving between Wi-Fi and mobile data breaks a request for a moment. The user's own server is asked
    /// again, but only for a few seconds: a command must not run long after it was spoken.
    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let began = ContinuousClock.now
        while true {
            do {
                return try await session.data(for: request)
            } catch let error as URLError where usesOwnServer && error.code != .cancelled && .now - began < .seconds(4) {
                try await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// The user's own server costs nothing, so it also gets the unfinished command: about once a second, for
    /// `partial` events, and as soon as the user pauses. When nothing follows that pause, its text is the final one.
    private func listenAhead(_ recording: CommandAudio) {
        guard usesOwnServer, !stopped else { return }
        guard recording.isOpen else {
            // It turned out to be noise. Whoever acted on its words waits for the end of the sentence.
            if recording.voicedFrames == 0, draft != nil { deliver(final: "") }
            return
        }
        let voiced = recording.voicedEver, isWhole = recording.isPausing
        if isWhole {
            if let draft, draft.isWhole, draft.voiced == voiced { return }
        } else {
            guard draftsRunning == 0, min(recording.voicedFrames, voiced - (draft?.voiced ?? 0)) >= 40 else { return }
        }
        guard var request = try? transcription(recording.soFar) else { return }
        // More was said since: nobody needs the answer about the earlier pause.
        if let draft, draft.isWhole { draft.text.cancel() }
        request.timeoutInterval = 4
        draftsRunning += 1
        let sentence = sentence
        draft = (Task { [request] in
            let text = try? await self.words(request)
            self.drafted(text, voiced: voiced, isWhole: isWhole, sentence: sentence)
            return text
        }, voiced, isWhole)
    }

    private func drafted(_ text: String?, voiced: Int, isWhole: Bool, sentence: Int) {
        draftsRunning -= 1
        guard !stopped, sentence == self.sentence, voiced > partial.voiced, var text else { return }
        if !isWhole {
            // The recording may have cut the last word in half.
            text = text.split(separator: " ").dropLast().joined(separator: " ").trimmingCharacters(in: .punctuationCharacters)
        }
        guard !text.isEmpty else { return }
        let isNew = text != partial.text
        partial = (text, voiced)
        if isNew { output.yield(.partial(text)) }
    }

    private func finish(_ clip: Data, voiced: Int) async throws {
        if let draft, draft.isWhole, draft.voiced == voiced, let text = await draft.text.value {
            deliver(final: text)
        } else {
            try await transcribe(clip)
        }
    }

    private func deliver(final text: String) {
        // Whoever got a partial waits for the end of its sentence, also when the whole of it was not understood.
        let text = text.isEmpty ? partial.text : text
        nextSentence()
        if !stopped, !text.isEmpty { output.yield(.utterance(text)) }
    }

    private func nextSentence() {
        sentence += 1
        draft = nil
        partial = ("", 0)
    }

    private func transcribe(_ wav: Data) async throws {
        var request = try transcription(wav)
        if usesOwnServer { request.timeoutInterval = 6 }
        do {
            deliver(final: try await words(request, insists: true))
        } catch let error as URLError where usesOwnServer && error.code != .cancelled {
            miss(Failure.serverUnreachable)
        } catch Failure.serverRejected(let code) where code >= 500 {
            miss(Failure.serverRejected(code))
        }
    }

    /// One lost sentence is no reason to stop listening.
    private func miss(_ failure: Failure) {
        nextSentence()
        if !stopped { output.yield(.missed(failure.localizedDescription)) }
    }

    private func words(_ request: URLRequest, insists: Bool = false) async throws -> String {
        let (data, response) = insists ? try await send(request) : try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidReply }
        guard (200..<300).contains(http.statusCode) else {
            throw usesOwnServer ? Failure.serverRejected(http.statusCode) : Failure.rejected(http.statusCode)
        }
        struct Transcript: Decodable { let text: String }
        guard let result = try? JSONDecoder().decode(Transcript.self, from: data) else { throw Failure.invalidReply }
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
