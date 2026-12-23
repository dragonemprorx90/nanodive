// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AVFoundation
import Speech

/// Turns microphone buffers into utterances using Apple Speech.
///
/// Recognition is restarted after each utterance:
/// an utterance ends when the transcript has not changed for `endpointSilence` seconds.
final class SpeechPipeline {
    enum Failure: Error, CustomStringConvertible {
        case microphoneDenied, speechDenied, recognizerUnavailable

        var description: String {
            switch self {
            case .microphoneDenied: "Microphone access was denied."
            case .speechDenied: "Speech recognition access was denied."
            case .recognizerUnavailable: "Speech recognition is not available for this language."
            }
        }
    }

    /// Called on the main queue with the transcript so far of the utterance in progress.
    var onPartial: ((String) -> Void)?
    /// Called on the main queue once per finished utterance.
    var onUtterance: ((String) -> Void)?

    /// Called on the main queue, after stopping, when recognition can't work: dictation is off, or the
    /// language needs a connection that isn't there.
    var onFailure: ((String) -> Void)?

    /// A long silence also ends in an error, but late. Only errors that come at once, one after another, count.
    struct FailureStreak {
        private var count = 0
        mutating func add(after seconds: TimeInterval) -> Bool {
            count = seconds < 1 ? count + 1 : 0
            return count >= 5
        }
        mutating func reset() { count = 0 }
    }

    /// Seconds without a transcript change that end an utterance.
    var endpointSilence: TimeInterval = 0.7

    /// Apple Speech and the user's own server listen for one language at a time.
    enum Language: String, CaseIterable {
        case english = "en-US", arabic = "ar-SA"
        static let setting = "appleSpeechLanguage"
        static var chosen: Language { UserDefaults.standard.string(forKey: setting).flatMap(Language.init) ?? .english }
        var title: String { self == .english ? "English" : "العربية" }
    }

    private let recognizer = SFSpeechRecognizer(
        locale: Locale(identifier: Language.chosen.rawValue))
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?

    // Main queue only.
    private var task: SFSpeechRecognitionTask?
    private var current = ""
    private var endpoint: DispatchWorkItem?
    private var running = false
    private var began = Date()
    private var streak = FailureStreak()
    private(set) var onDevice = false
    /// The language on this iPhone doesn't work: Apple's servers get a try before giving up.
    private var localFailed = false
    private(set) var restarts = 0
    private(set) var lastError = ""

    var isAvailable: Bool { recognizer?.isAvailable == true }
    static var worksOffline: Bool { SFSpeechRecognizer(locale: Locale(identifier: Language.chosen.rawValue))?.supportsOnDeviceRecognition == true }

    static func requestPermissions() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.microphoneDenied }
        var status = SFSpeechRecognizer.authorizationStatus()
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
        }
        guard status == .authorized else { throw Failure.speechDenied }
    }

    func start() throws {
        guard !running else { return }
        guard let recognizer, recognizer.isAvailable else { throw Failure.recognizerUnavailable }

        running = true
        beginRecognition()
    }

    func stop() {
        guard running else { return }
        running = false
        endpoint?.cancel()
        endpoint = nil
        endRecognition()
        current = ""
    }

    // MARK: - Audio thread

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { request?.append(buffer) }
    }

    // MARK: - Recognition (main queue)

    private func beginRecognition() {
        guard running, let recognizer else { return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        onDevice = recognizer.supportsOnDeviceRecognition && !localFailed
        request.requiresOnDeviceRecognition = onDevice
        // Its name, which would otherwise be written as a commoner word.
        request.contextualStrings = ["Musa", "Hey Musa", "موسى"]

        lock.lock()
        self.request = request
        lock.unlock()

        began = Date()
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                self?.handle(result: result, error: error, for: request)
            }
        }
    }

    private func endRecognition() {
        lock.lock()
        let old = request
        request = nil
        lock.unlock()
        old?.endAudio()
        task?.cancel()
        task = nil
    }

    private func handle(result: SFSpeechRecognitionResult?, error: Error?, for request: SFSpeechAudioBufferRecognitionRequest) {
        lock.lock()
        let isCurrent = request === self.request
        lock.unlock()
        guard running, isCurrent else { return }

        if let result {
            let text = result.bestTranscription.formattedString
            if text != current {
                streak.reset()
                current = text
                onPartial?(text)
                scheduleEndpoint()
            }
            if result.isFinal {
                finishUtterance()
                return
            }
        }
        if let error {
            // Long silences end a task with an error; start a fresh one.
            lastError = (error as NSError).localizedDescription
            if streak.add(after: Date().timeIntervalSince(began)) {
                if onDevice {
                    localFailed = true
                    streak.reset()
                    return finishUtterance(restartAfter: 0.3)
                }
                stop()
                onFailure?("Apple Speech isn’t working. Check your connection and that Dictation is on in Settings › General › Keyboard, or choose another voice input. (\(lastError))")
                return
            }
            finishUtterance(restartAfter: 0.3)
        }
    }

    private func scheduleEndpoint() {
        endpoint?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.finishUtterance() }
        endpoint = item
        DispatchQueue.main.asyncAfter(deadline: .now() + endpointSilence, execute: item)
    }

    private func finishUtterance(restartAfter delay: TimeInterval = 0) {
        endpoint?.cancel()
        endpoint = nil
        let text = current.trimmingCharacters(in: .whitespacesAndNewlines)
        current = ""
        endRecognition()
        if !text.isEmpty {
            onUtterance?(text)
        }
        restarts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.running, self.task == nil else { return }
            self.beginRecognition()
        }
    }
}
