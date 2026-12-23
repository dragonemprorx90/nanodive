// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AVFoundation
import XCTest
@testable import Stardive

@MainActor
final class AudioInputMonitorTests: XCTestCase {
    private final class Input {
        let engine = AVAudioEngine()
        let center = NotificationCenter()
        var events: [String] = []
        var refuse = false
        var stale = true

        @MainActor func monitor() -> AudioInputMonitor {
            AudioInputMonitor(center: center, engine: { self.engine }, needsRestart: { self.stale }, pause: {
                self.events.append("pause")
            }, resume: {
                self.events.append("resume")
                if self.refuse { throw CocoaError(.featureUnsupported) }
            }, fail: { _ in self.events.append("error") })
        }

        func interrupt(_ type: AVAudioSession.InterruptionType, _ info: [String: UInt] = [:]) {
            center.post(name: AVAudioSession.interruptionNotification, object: nil,
                        userInfo: info.merging([AVAudioSessionInterruptionTypeKey: type.rawValue]) { $1 })
        }

        func changeRoute() {
            center.post(name: AVAudioSession.routeChangeNotification, object: nil,
                        userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        }
    }

    func testUnpluggedMicrophoneRecoversWithoutAnInterruptionEnd() async throws {
        let input = Input()
        let monitor = input.monitor()
        defer { monitor.stop() }
        input.interrupt(.began, [AVAudioSessionInterruptionReasonKey: AVAudioSession.InterruptionReason.routeDisconnected.rawValue])
        input.changeRoute()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause", "resume"])
    }

    func testInputThatStillFitsIsLeftAloneAndEndlessRestartsStop() async throws {
        let input = Input()
        let monitor = input.monitor()
        defer { monitor.stop() }
        input.stale = false
        input.changeRoute()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, [])
        input.stale = true
        for _ in 0..<8 {
            input.changeRoute()
            try await Task.sleep(for: .milliseconds(300))
        }
        XCTAssertEqual(input.events.filter { $0 == "resume" }.count, 6)
        XCTAssertEqual(input.events.last, "error")
    }

    func testInterruptionWaitsForSystemRecommendation() async throws {
        let input = Input()
        let monitor = input.monitor()
        defer { monitor.stop() }
        input.interrupt(.began)
        input.changeRoute()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause"])
        XCTAssertTrue(monitor.paused)
        input.interrupt(.ended, [AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue])
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause", "resume"])
        XCTAssertFalse(monitor.paused)
        input.interrupt(.began)
        input.interrupt(.ended)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(input.events, ["pause", "resume", "pause", "error"])
    }

    func testRouteAndEngineChangesCoalesceAndStopPreventsRestart() async throws {
        let input = Input()
        let monitor = input.monitor()
        input.center.post(name: .AVAudioEngineConfigurationChange, object: AVAudioEngine())
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(input.events, [])
        input.changeRoute()
        input.center.post(name: .AVAudioEngineConfigurationChange, object: input.engine)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause", "resume"])
        input.center.post(name: .AVAudioEngineConfigurationChange, object: input.engine)
        try await Task.sleep(for: .milliseconds(50))
        monitor.stop()
        input.changeRoute()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause", "resume", "pause"])
    }

    func testResetAndFailedRestartReportAnError() async throws {
        let input = Input()
        input.refuse = true
        let monitor = input.monitor()
        defer { monitor.stop() }
        input.center.post(name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        try await Task.sleep(for: .milliseconds(3300))
        XCTAssertEqual(input.events, ["pause", "resume", "resume", "resume", "error"])
    }

    func testMicrophoneThatIsBusyAtFirstComesBack() async throws {
        let input = Input()
        input.refuse = true
        let monitor = input.monitor()
        defer { monitor.stop() }
        input.changeRoute()
        try await Task.sleep(for: .milliseconds(500))
        input.refuse = false
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(input.events, ["pause", "resume", "resume"])
        XCTAssertFalse(monitor.paused)
    }

    func testWatchdogRetriesOnceUntilBuffersMoveAgain() async throws {
        let input = Input()
        let monitor = input.monitor()
        defer { monitor.stop() }
        monitor.check(buffers: 3)
        monitor.check(buffers: 3, now: .now + .seconds(3))
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(input.events, ["pause", "resume"])
        monitor.check(buffers: 4)
        monitor.check(buffers: 4, now: .now + .seconds(3))
        try await Task.sleep(for: .milliseconds(300))
        monitor.check(buffers: 4, now: .now + .seconds(3))
        XCTAssertEqual(input.events, ["pause", "resume", "pause", "resume", "error"])
    }

    func testReplacementTapsConvertNewInputRateAndDeliverNativeAudio() throws {
        let bytes = NSLock()
        final class Count: @unchecked Sendable { var value = 0 }
        for rate in [48_000, 44_100] {
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate)))
            buffer.frameLength = buffer.frameCapacity
            buffer.floatChannelData![0].update(repeating: 0.0625, count: rate)
            let count = Count()
            let tap = MicCapture.Tap(output: .pcm16 { data in bytes.withLock { count.value += data.count } },
                                     sampleRate: Double(rate))
            XCTAssertEqual(tap.receive(buffer), 0.5)
            XCTAssertTrue((31_960...32_000).contains(bytes.withLock { count.value }))
            var nativeRate: Double?
            let native = MicCapture.Tap(output: .native { nativeRate = $0.format.sampleRate }, sampleRate: Double(rate))
            XCTAssertEqual(native.receive(buffer), 0.5)
            XCTAssertEqual(nativeRate, Double(rate))
        }
    }
}
