import AVFoundation
import SonioxSpeech

/// Speaks replies with the user's own voice server, or the iPhone's voice when it can't, and gives way as soon as the user talks.
@MainActor
final class ReplySpeaker {
    private let server: VoiceServer?
    /// The server is left alone for a while after a failure, so replies don't wait for it each time.
    private var serverRests = ContinuousClock.now
    private let mic: MicCapture
    private let report: (String) -> Void
    private var speaking: Task<Void, Never>?
    private var audible = false
    private var bargeIn = BargeIn()
    private var current = ""
    /// What may still come back through the microphone, until `echoUntil` once the reply is over.
    private var echo = ""
    private var echoUntil = ContinuousClock.now

    init(server: VoiceServer?, mic: MicCapture, report: @escaping (String) -> Void) {
        self.server = server
        self.mic = mic
        self.report = report
    }

    /// A finished task repeats its answer, so the same text is spoken once per command.
    func say(_ text: String) {
        let text = Self.inEnglishLetters(text)
        guard !text.isEmpty, text != current else { return }
        silence()
        current = text
        speaking = Task { [weak self] in
            do {
                // Sentence by sentence, fetching ahead: the first words come sooner.
                let sentences = VoiceServer.sentences(text)
                var next = sentences.first.map { first in Task { [weak self] in try await self?.speech(first) } }
                for index in sentences.indices {
                    guard let audio = try await next?.value ?? nil else { break }
                    try Task.checkCancellation()
                    next = index + 1 < sentences.count ? Task { [weak self] in try await self?.speech(sentences[index + 1]) } : nil
                    guard let self else { return }
                    try await self.play(audio, sentence: sentences[index])
                    try Task.checkCancellation()
                }
            } catch {
                if !Task.isCancelled { self?.report("reply not spoken: \(error.localizedDescription)") }
            }
            guard !Task.isCancelled else { return }
            self?.finished()
        }
    }

    /// The voices only speak English; an Arabic name the model left in is spelled out.
    static func inEnglishLetters(_ text: String) -> String {
        text.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? text
    }

    private func speech(_ sentence: String) async throws -> AVAudioPCMBuffer {
        // The server refuses text without a letter, such as "42".
        if let server, sentence.contains(where: { $0.isASCII && $0.isLetter }), serverRests <= .now {
            do { return try await server.speech(sentence) } catch {
                try Task.checkCancellation()
                report("voice server didn’t speak: \(error.localizedDescription)")
                serverRests = .now + .seconds(60)
            }
        }
        return try await SystemVoice.speech(sentence)
    }

    /// The user's words without the reply's, or nil when only the reply was heard.
    func clean(_ heard: String) -> String? {
        guard audible || ContinuousClock.now < echoUntil else { return heard }
        return EchoFilter.clean(heard, spoken: echo)
    }

    /// The user said something: drop the reply.
    func interrupt() {
        silence()
        current = ""
    }

    func check(level: Float) {
        // Without echo cancelling the reply itself is loud; then only recognised words interrupt it.
        guard audible, mic.cancelsEcho else { return }
        switch bargeIn.check(level: level) {
        case .pause: mic.player?.pause()
        case .resume: resume()
        case nil: break
        }
    }

    private func play(_ audio: AVAudioPCMBuffer, sentence: String) async throws {
        guard let player = mic.player, mic.engine?.isRunning == true else { throw CancellationError() }
        if !audible {
            if ContinuousClock.now >= echoUntil { echo = "" }
            bargeIn.restart()
            audible = true
            player.play()
        }
        echo += " " + sentence
        await player.scheduleBuffer(VoiceServer.louder(audio), completionCallbackType: .dataPlayedBack)
    }

    private func resume() {
        guard let player = mic.player, mic.engine?.isRunning == true else { return }
        player.play()
    }

    private func silence() {
        speaking?.cancel()
        speaking = nil
        guard audible else { return }
        // Stopping also releases a task waiting for its sentence to end.
        mic.player?.stop()
        finished()
    }

    private func finished() {
        guard audible else { return }
        audible = false
        bargeIn.restart()
        // The recognizer needs a pause and a moment before the last words come back.
        echoUntil = .now + .seconds(3)
    }
}
