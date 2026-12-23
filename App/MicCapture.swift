// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AVFoundation
import SonioxSpeech

/// Both recognizers share this input path so an audio route change rebuilds either tap.
final class MicCapture {
    static let outputSampleRate: Double = 16_000

    enum Output {
        case native((AVAudioPCMBuffer) -> Void)
        case pcm16(@Sendable (Data) -> Void)
        case meterOnly
    }

    private(set) var engine: AVAudioEngine?
    /// Plays spoken replies through the engine that hears, so echo cancelling knows what to remove.
    private(set) var player: AVAudioPlayerNode?
    /// False over Bluetooth, where the reply can reach the microphone's level untouched.
    private(set) var cancelsEcho = false
    private var active = false
    private var route = ""
    private var starts: [ContinuousClock.Instant] = []
    private let lock = NSLock()
    private var buffers = 0
    private var latestLevel: Float = 0

    /// Monotonic across tap replacements, so the monitor can detect a stalled replacement.
    var stats: (buffers: Int, level: Float) {
        lock.lock(); defer { lock.unlock() }
        return (buffers, latestLevel)
    }

    func start(_ output: Output = .meterOnly, speaks: Bool = false) throws {
        guard engine == nil else { return }
        let session = AVAudioSession.sharedInstance()
        // Mixing keeps other apps' audio playing while we listen.
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try session.setActive(true)
        active = true
        starts = starts.filter { .now - $0 < .seconds(15) } + [.now]
        // Echo cancelling puts Bluetooth headphones in call mode, and that switch stops the engine again.
        // They need none; it is also dropped when the input keeps restarting for another reason.
        cancelsEcho = speaks && !Self.isBluetooth(session.currentRoute) && starts.count <= 3
        if cancelsEcho { try session.setMode(.voiceChat) }

        do {
            let engine = AVAudioEngine()
            let input = engine.inputNode
            if cancelsEcho {
                try input.setVoiceProcessingEnabled(true)
                input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
            }
            if speaks {
                let player = AVAudioPlayerNode()
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: VoiceServer.speechFormat)
                self.player = player
            }
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0,
                  format.commonFormat == .pcmFormatFloat32, !format.isInterleaved else {
                throw MicError.noInput
            }
            let tap = Tap(output: output, sampleRate: format.sampleRate)
            let size: AVAudioFrameCount = if case .native = output { 1024 } else { 2048 }
            input.installTap(onBus: 0, bufferSize: size, format: format) { [weak self] buffer, _ in
                guard let self, let level = tap.receive(buffer) else { return }
                self.lock.withLock {
                    self.buffers += 1
                    self.latestLevel = level
                }
            }
            self.engine = engine
            engine.prepare()
            try engine.start()
            // Echo cancelling may move the sound to the small speaker at the ear.
            if session.currentRoute.outputs.contains(where: { $0.portType == .builtInReceiver }) { try? session.overrideOutputAudioPort(.speaker) }
            route = Self.describe(session.currentRoute)
        } catch {
            stop()
            throw error
        }
    }

    /// `restarting` keeps the session: letting it go moves headphones to another mode and back,
    /// and each move asks for one more restart.
    func stop(restarting: Bool = false) {
        player?.stop()
        player = nil
        if let engine {
            self.engine = nil
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        guard active, !restarting else { return }
        active = false
        starts = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Whether the running input no longer fits the devices in use.
    var needsRestart: Bool {
        engine?.isRunning != true || Self.describe(AVAudioSession.sharedInstance().currentRoute) != route
    }

    private static func isBluetooth(_ route: AVAudioSessionRouteDescription) -> Bool {
        route.outputs.contains { [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE].contains($0.portType) }
    }

    private static func describe(_ route: AVAudioSessionRouteDescription) -> String {
        "\(route.inputs.map(\.uid)) \(isBluetooth(route))"
    }

    private enum MicError: LocalizedError {
        case noInput
        var errorDescription: String? { "No usable microphone input is available." }
    }

    // One tap owns one converter; only its serial audio callback touches the filter history.
    final class Tap: @unchecked Sendable {
        let output: Output
        var converter: PCM16Converter?

        init(output: Output, sampleRate: Double) {
            self.output = output
            if case .pcm16 = output {
                converter = PCM16Converter(inputSampleRate: sampleRate, outputSampleRate: MicCapture.outputSampleRate)
            }
        }

        func receive(_ buffer: AVAudioPCMBuffer) -> Float? {
            guard buffer.frameLength > 0, let channel = buffer.floatChannelData?[0] else { return nil }
            let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
            var sum: Float = 0
            for sample in samples { sum += sample * sample }
            switch output {
            case .pcm16(let send):
                if let data = converter?.convert(samples) { send(data) }
            case .native(let send): send(buffer)
            case .meterOnly: break
            }
            return min(1, (sum / Float(samples.count)).squareRoot() * 8)
        }
    }
}
