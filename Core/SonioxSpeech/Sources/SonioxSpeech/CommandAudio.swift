// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation

/// Endpoints that accept files need one WAV per command, not a request per mic buffer.
/// At 16 kHz each 20 ms frame contains 320 little-endian mono samples.
struct CommandAudio {
    private static let frameSize = 640
    private var pending = Data()
    private var samples = Data()
    private(set) var voicedFrames = 0
    /// Never starts over, so it tells whether anything was said since an earlier moment.
    private(set) var voicedEver = 0
    private var quietFrames = 0
    /// Loudness of the last two seconds. Their quiet moments are the room, also while someone talks.
    private var recent = Array(repeating: 40.0, count: 100)
    private var loudest = 0.0
    /// Set once a recording grew too long; everything up to the next pause is dropped.
    private(set) var discarding = false

    mutating func append(_ chunk: Data) -> [Data] {
        var clips: [Data] = []
        pending.append(chunk)
        while pending.count >= Self.frameSize {
            let frame = pending.prefix(Self.frameSize)
            let energy = frame.withUnsafeBytes { bytes -> Double in
                var total = 0.0
                for i in stride(from: 0, to: bytes.count, by: 2) {
                    let value = Double(bytes.loadUnaligned(fromByteOffset: i, as: Int16.self))
                    total += value * value
                }
                return (total / 320).squareRoot()
            }
            samples.append(frame)
            pending.removeFirst(Self.frameSize)
            recent = recent.dropFirst() + [energy]
            let room = recent.sorted()[10]
            if energy > max(90, room * 2.2) {
                voicedFrames += 1
                voicedEver += 1
                loudest = max(loudest, energy)
                quietFrames = 0
            } else if voicedFrames == 0 {
                // Keep 400 ms of leading audio for a soft first word.
                samples = samples.suffix(Self.frameSize * 20)
            } else {
                quietFrames += 1
                // 0.8 s: people pause inside a sentence. A single word such as "stop" waits only 0.5 s,
                // and who has talked for three seconds gets 1.1 s to think.
                if quietFrames >= (voicedFrames < 20 ? 25 : voicedFrames < 150 || discarding ? 40 : 55) {
                    // A fan that starts is as loud at the end; after speech it gets quieter.
                    if voicedFrames >= 5, !discarding, energy * 1.5 < loudest { clips.append(wav()) }
                    loudest = 0
                    samples = Data()
                    discarding = false
                    voicedFrames = 0
                    quietFrames = 0
                }
            }
            // Never execute an arbitrary fragment of a long or noisy recording.
            if samples.count > 30 * 32_000 {
                samples = Data()
                discarding = true
                quietFrames = 0
            }
        }
        return clips
    }

    /// Whether a command is being spoken.
    var isOpen: Bool { voicedFrames >= 5 && !discarding }
    /// Whether it may just have ended: 0.2 s of quiet.
    var isPausing: Bool { isOpen && quietFrames >= 10 }
    /// The command so far.
    var soFar: Data { wav() }

    /// Half a second of nothing, as a recording.
    static func silence() -> Data {
        var recording = CommandAudio()
        recording.samples = Data(count: 16_000)
        return recording.wav()
    }

    private func wav() -> Data {
        var data = Data("RIFF".utf8)
        func write<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        write(UInt32(36 + samples.count))
        data.append(contentsOf: "WAVEfmt ".utf8)
        write(UInt32(16))
        write(UInt16(1))
        write(UInt16(1))
        write(UInt32(16_000))
        write(UInt32(32_000))
        write(UInt16(2))
        write(UInt16(16))
        data.append(contentsOf: "data".utf8)
        write(UInt32(samples.count))
        data.append(samples)
        return data
    }
}
