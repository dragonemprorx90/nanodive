import AVFoundation
import Foundation

/// The user's own speech server, written as one link that holds its key: `http://KEY@host:port`.
/// It takes a WAV at `POST /hear` and answers `{"text": "..."}`; `POST /say` takes `{"text": "..."}` and answers a WAV.
public struct VoiceServer: Sendable, Equatable {
    let base: URL
    let key: String
    /// The language to listen for, such as "en". Without it the server guesses, and may take accented English for Arabic.
    public var language: String?

    public init?(link: String) {
        guard var parts = URLComponents(string: link), parts.scheme == "http" || parts.scheme == "https",
              parts.host?.isEmpty == false, let key = parts.user, !key.isEmpty, parts.password == nil,
              parts.path.isEmpty || parts.path == "/", parts.query == nil, parts.fragment == nil else { return nil }
        parts.user = nil
        parts.path = ""
        guard let base = parts.url else { return nil }
        self.base = base
        self.key = key
    }

    /// Answers 200 only for the right key.
    public func healthRequest() -> URLRequest { request("health") }

    /// The first request after a quiet spell takes seconds longer. A moment of silence takes that wait instead of a command.
    public func wake() async {
        _ = try? await URLSession.shared.data(for: transcription(of: CommandAudio.silence()))
    }

    func transcription(of wav: Data) -> URLRequest {
        var request = request("hear")
        request.httpMethod = "POST"
        request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        request.setValue(language, forHTTPHeaderField: "Speech-Language")
        request.httpBody = wav
        return request
    }

    /// What `/say` answers with: mono, 16 bit, at this rate. Below the voice's own rate, which makes it deeper.
    public static let speechFormat = AVAudioFormat(standardFormatWithSampleRate: 21_120, channels: 1)!

    public static func sentences(_ text: String) -> [String] {
        // Voices read emoji out by name.
        let text = String(text.filter { character in
            !character.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
        })
        var found: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty { found += parts(of: sentence) }
        }
        return found
    }

    /// A long sentence takes the server seconds to speak: cut it at its commas, into parts of 60 characters or more.
    private static func parts(of sentence: String) -> [String] {
        guard sentence.count > 140 else { return [sentence] }
        var parts = [""]
        for word in sentence.split(separator: " ") {
            parts[parts.count - 1] += (parts[parts.count - 1].isEmpty ? "" : " ") + word
            if parts[parts.count - 1].count >= 60, let last = word.last, ",;:،؛".contains(last) { parts.append("") }
        }
        return parts.filter { !$0.isEmpty }
    }

    public func speech(_ sentence: String) async throws -> AVAudioPCMBuffer {
        var request = request("say")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["text": sentence])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let buffer = Self.buffer(wav: data) else {
            throw URLError(.badServerResponse)
        }
        return buffer
    }

    static func buffer(wav: Data) -> AVAudioPCMBuffer? {
        let header = Data(wav.prefix(44)), samples = Data(wav.dropFirst(44))
        let count = samples.count / 2
        guard header.count == 44, header.prefix(4) == Data("RIFF".utf8), count > 0,
              header.withUnsafeBytes({ $0.loadUnaligned(fromByteOffset: 24, as: UInt32.self) }) == UInt32(speechFormat.sampleRate),
              let buffer = AVAudioPCMBuffer(pcmFormat: speechFormat, frameCapacity: AVAudioFrameCount(count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        samples.withUnsafeBytes { bytes in
            for index in 0..<count { channel[index] = Float(bytes.loadUnaligned(fromByteOffset: index * 2, as: Int16.self)) / 32_768 }
        }
        return buffer
    }

    /// The iPhone plays quietly while it cancels echo. About 9 dB more, with the peaks rounded off instead of cut.
    public static func louder(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
        for channel in 0..<Int(buffer.format.channelCount) {
            guard let samples = buffer.floatChannelData?[channel] else { continue }
            for index in 0..<Int(buffer.frameLength) { samples[index] = tanh(samples[index] * 3) }
        }
        return buffer
    }

    private func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        return request
    }
}
