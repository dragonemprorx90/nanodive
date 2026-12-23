import AVFoundation
import SonioxSpeech

/// The iPhone's own voice, for when the user's voice server can't speak. It gives audio rather than
/// playing it, so it goes through the same player, echo cancelling and interruption as the server's.
enum SystemVoice {
    static let setting = "systemVoice"

    /// The English voices on this iPhone, the best ones first, without the joke ones.
    static func voices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { ($1.quality.rawValue, $0.name, $0.language) < ($0.quality.rawValue, $1.name, $1.language) }
    }

    static func title(_ voice: AVSpeechSynthesisVoice) -> String {
        let country = voice.language.split(separator: "-").last.flatMap { Locale.current.localizedString(forRegionCode: String($0)) } ?? voice.language
        return "\(voice.name) (\(country))"
    }

    static func utterance(_ text: String) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        if let chosen = UserDefaults.standard.string(forKey: setting).flatMap(AVSpeechSynthesisVoice.init(identifier:)) {
            utterance.voice = chosen
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
            utterance.pitchMultiplier = 0.8
        }
        return utterance
    }

    static func speech(_ sentence: String) async throws -> AVAudioPCMBuffer {
        let utterance = utterance(sentence)
        let synthesizer = AVSpeechSynthesizer()
        let (chunks, output) = AsyncStream.makeStream(of: (samples: [Float], rate: Double).self)
        synthesizer.write(utterance) { buffer in
            // An empty buffer marks the end.
            guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else { return output.finish() }
            output.yield((samples(of: pcm), pcm.format.sampleRate))
        }
        let limit = Task {
            try await Task.sleep(for: .seconds(8))
            output.finish()
        }
        defer {
            limit.cancel()
            synthesizer.stopSpeaking(at: .immediate)
        }
        var all: [Float] = [], rate = 0.0
        for await chunk in chunks {
            all += chunk.samples
            rate = chunk.rate
        }
        try Task.checkCancellation()
        guard let buffer = converted(all, rate: rate) else { throw CocoaError(.featureUnsupported) }
        return buffer
    }

    private static func samples(of buffer: AVAudioPCMBuffer) -> [Float] {
        let count = Int(buffer.frameLength), step = buffer.stride
        if let floats = buffer.floatChannelData?[0] { return (0..<count).map { floats[$0 * step] } }
        if let shorts = buffer.int16ChannelData?[0] { return (0..<count).map { Float(shorts[$0 * step]) / 32_768 } }
        return []
    }

    static func converted(_ samples: [Float], rate: Double) -> AVAudioPCMBuffer? {
        let target = VoiceServer.speechFormat
        guard !samples.isEmpty, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let converter = AVAudioConverter(from: format, to: target),
              let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(samples.count) * target.sampleRate / rate) + 64)
        else { return nil }
        input.frameLength = input.frameCapacity
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        var given = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            status.pointee = given ? .endOfStream : .haveData
            defer { given = true }
            return given ? nil : input
        }
        return error == nil && output.frameLength > 0 ? output : nil
    }
}
