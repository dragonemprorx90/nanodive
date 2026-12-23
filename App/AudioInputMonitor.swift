// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AVFoundation

/// One monitor per session. A stopped engine can leave a perfectly healthy speech
/// connection open, so network failures alone can't tell us when the mic is gone.
@MainActor
final class AudioInputMonitor {
    private let center: NotificationCenter
    private var observers: [NSObjectProtocol] = []
    private let pause: () -> Void
    private let resume: () async throws -> Void
    private let fail: (String) -> Void
    private var restart: Task<Void, Never>?
    private var interrupted = false
    private var lastCount = 0
    private var lastBuffer = ContinuousClock.now
    private var retried = false
    private var recoveries: [ContinuousClock.Instant] = []
    private(set) var paused = false

    init(center: NotificationCenter = .default, engine: @escaping () -> AVAudioEngine?,
         needsRestart: @escaping () -> Bool,
         pause: @escaping () -> Void, resume: @escaping () async throws -> Void,
         fail: @escaping (String) -> Void) {
        self.center = center
        self.pause = pause
        self.resume = resume
        self.fail = fail
        observe(AVAudioSession.interruptionNotification) { monitor, notification in
            guard let info = notification.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            switch AVAudioSession.InterruptionType(rawValue: raw) {
            case .began:
                // An unplugged microphone may never send .ended; the route change recovers it.
                let reason = info[AVAudioSessionInterruptionReasonKey] as? UInt
                guard reason != AVAudioSession.InterruptionReason.routeDisconnected.rawValue else { return }
                monitor.interruptionBegan()
            case .ended:
                let options = AVAudioSession.InterruptionOptions(rawValue: info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                monitor.interruptionEnded(shouldResume: options.contains(.shouldResume))
            default: break
            }
        }
        observe(AVAudioSession.routeChangeNotification) { monitor, notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt else { return }
            switch AVAudioSession.RouteChangeReason(rawValue: raw) {
            case .noSuitableRouteForCategory:
                monitor.recover()
            case .newDeviceAvailable, .oldDeviceUnavailable, .routeConfigurationChange:
                // Our own start posts these too; an input that still fits needs no restart.
                if needsRestart() { monitor.recover() }
            default: break
            }
        }
        observe(.AVAudioEngineConfigurationChange) { monitor, notification in
            guard let current = engine(), notification.object as? AVAudioEngine === current, !current.isRunning else { return }
            monitor.recover()
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { monitor, _ in monitor.recover() }
    }

    private func interruptionBegan() {
        guard !interrupted, !observers.isEmpty else { return }
        interrupted = true
        suspend()
    }

    private func interruptionEnded(shouldResume: Bool) {
        guard interrupted, !observers.isEmpty else { return }
        interrupted = false
        if shouldResume {
            recover()
        } else {
            failed("Microphone interrupted. Tap Talk to start again.")
        }
    }

    private func observe(_ name: Notification.Name, _ handle: @escaping (AudioInputMonitor, Notification) -> Void) {
        observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
            // Never tear down the engine on its internal notification thread.
            DispatchQueue.main.async {
                guard let self, !self.observers.isEmpty else { return }
                handle(self, note)
            }
        })
    }

    func check(buffers: Int, now: ContinuousClock.Instant = .now) {
        guard !paused, !observers.isEmpty else { return }
        if buffers != lastCount {
            lastCount = buffers
            lastBuffer = now
            retried = false
        } else if now - lastBuffer >= .seconds(2) {
            if retried {
                failed("No microphone audio. Check your input device and tap Talk again.")
            } else {
                retried = true
                recover()
            }
        }
    }

    private func suspend() {
        restart?.cancel()
        restart = nil
        paused = true
        pause()
    }

    private func recover() {
        guard !interrupted, restart == nil else { return }
        recoveries = recoveries.filter { .now - $0 < .seconds(15) } + [.now]
        guard recoveries.count <= 6 else {
            return failed("The microphone keeps restarting. Disconnect your headphones, then tap Talk again.")
        }
        if !paused { suspend() }
        restart = Task { [weak self] in
            // A single route switch often posts several engine and session notifications. A call or headset
            // that is just letting go of the microphone makes the first restart fail, so it gets three.
            for (attempt, wait) in [200, 800, 2000].enumerated() {
                try? await Task.sleep(for: .milliseconds(wait))
                guard let self, !Task.isCancelled else { return }
                do {
                    try await resume()
                    guard !Task.isCancelled else { return }
                    lastBuffer = .now
                    paused = false
                    restart = nil
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    if attempt == 2 { failed("Could not restart the microphone. \(error.localizedDescription)") }
                }
            }
        }
    }

    private func failed(_ message: String) {
        stop()
        fail(message)
    }

    func stop() {
        observers.forEach(center.removeObserver)
        observers.removeAll()
        restart?.cancel()
        restart = nil
    }
}
