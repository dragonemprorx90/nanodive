import AVFoundation
import AVKit
import StardiveProtocol
import SwiftUI
import UIKit

/// The orb and cursor. iOS lets no app draw over other apps except in a Picture in Picture window,
/// so that is where they go once Stardive is no longer in front.
@MainActor
final class FloatingScreen: NSObject {
    typealias Phase = StardiveActivityAttributes.Phase

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    }

    let view = LayerView()
    var level: Float = 0
    var phase = Phase.listening { didSet { if phase != oldValue { changed = true } } }
    var warning: FloatingArtwork.Warning? { didSet { if warning != oldValue { changed = true } } }
    private var layer: AVSampleBufferDisplayLayer { view.layer as! AVSampleBufferDisplayLayer }
    private var window: AVPictureInPictureController?
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var art = FloatingArtwork(size: .zero)
    private var screenshot: UIImage?
    private var from = CGPoint.zero
    private var to = CGPoint.zero
    private var moved = -Double.infinity
    private var taps = false
    private var changed = true
    private var started = 0.0
    private let glide = 0.3, spread = 0.45

    func start(floats: Bool, eye: EyeStyle) {
        stop()
        art.eye = eye
        art.tint = eye.tint
        started = CACurrentMediaTime()
        let screen = UIScreen.main.bounds.size
        // Square, so the eye fills it: a window shaped like the screen looks like a video and hides half of it.
        art.size = CGSize(width: 360, height: 360)
        art.screen = CGSize(width: 360, height: 360 * screen.height / screen.width)
        screenshot = nil
        warning = nil
        from = CGPoint(x: art.screen.width / 2, y: art.screen.height / 2)
        to = from
        moved = -.infinity
        layer.videoGravity = .resizeAspect
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        guard floats, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let window = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: layer, playbackDelegate: self))
        window.requiresLinearPlayback = true
        window.canStartPictureInPictureAutomaticallyFromInline = true
        self.window = window
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let window = self?.window, window.isPictureInPicturePossible, !window.isPictureInPictureActive else { return }
                    window.startPictureInPicture()
                }
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.window?.stopPictureInPicture() }
            },
        ]
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        timer?.invalidate()
        timer = nil
        window?.stopPictureInPicture()
        window = nil
    }

    func show(_ look: Observation) {
        guard timer != nil, let jpeg = look.jpeg, let image = UIImage(data: jpeg) else { return }
        // Decoded once, not on every frame.
        screenshot = image.preparingForDisplay() ?? image
        changed = true
    }

    func perform(_ action: Action, on look: Observation) {
        guard timer != nil, let move = CursorMove(action, on: look) else { return }
        func place(_ point: (x: Double, y: Double)) -> CGPoint {
            CGPoint(x: point.x / look.width * art.screen.width, y: point.y / look.height * art.screen.height)
        }
        from = move.from.map(place) ?? position(at: CACurrentMediaTime())
        to = place(move.to)
        taps = action.isTap
        moved = CACurrentMediaTime()
        changed = true
    }

    private func position(at now: Double) -> CGPoint {
        let left = 1 - min(1, max(0, (now - moved) / glide))
        let done = 1 - left * left * left
        return CGPoint(x: from.x + (to.x - from.x) * done, y: from.y + (to.y - from.y) * done)
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let orb = phase == .listening || screenshot == nil || UIApplication.shared.applicationState == .active
        let moving = now - moved < glide + spread + 0.1
        // Still pictures are not redrawn: the runner waits for the screen to stop changing.
        guard orb || changed || moving else { return }
        changed = false
        // Fades while the eye shows; the window with the cursor is drawn too seldom for that.
        art.tint = art.tint.blended(with: phase == .listening ? art.eye.tint : UIColor(phase.color(art.eye.theme)), orb ? 0.15 : 1)
        // The eye opens when a session starts.
        let shut = 1 - min(1, max(0, (now - started - 0.25) / 0.7))
        art.opened = 1 - shut * shut * shut
        // Normal speech is only about 0.2; the root lifts it. It fades slowly, so words run together.
        let loud = CGFloat(max(0, level - 0.03)).squareRoot()
        art.level += (loud - art.level) * (loud > art.level ? 0.4 : 0.08)
        // Turns faster the louder you talk.
        art.turn += min(now - art.time, 0.1) * (0.8 + Double(min(1, art.level)) * 6)
        art.time = now
        art.fills = UIApplication.shared.applicationState != .active
        art.screenshot = orb ? nil : screenshot
        art.warning = warning
        art.cursor = position(at: now)
        let ring = (now - moved - glide) / spread
        art.ripple = taps && (0...1).contains(ring) ? CGFloat(ring) : nil
        if let frame = frame() {
            if layer.sampleBufferRenderer.status == .failed { layer.sampleBufferRenderer.flush() }
            layer.sampleBufferRenderer.enqueue(frame)
        }
    }

    private func frame() -> CMSampleBuffer? {
        let width = Int(art.size.width), height = Int(art.size.height)
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &pixels)
        guard let pixels else { return nil }
        CVPixelBufferLockBaseAddress(pixels, [])
        if let context = CGContext(data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            art.draw(in: context)
            UIGraphicsPopContext()
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        guard let format = try? CMVideoFormatDescription(imageBuffer: pixels) else { return nil }
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        guard let sample = try? CMSampleBuffer(imageBuffer: pixels, formatDescription: format, sampleTiming: timing) else { return nil }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) as? [NSMutableDictionary] {
            attachments.first?[kCMSampleAttachmentKey_DisplayImmediately] = true
        }
        return sample
    }
}

extension FloatingScreen: @preconcurrency AVPictureInPictureSampleBufferPlaybackDelegate {
    func pictureInPictureController(_: AVPictureInPictureController, setPlaying _: Bool) {}
    func pictureInPictureControllerTimeRangeForPlayback(_: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }
    func pictureInPictureControllerIsPlaybackPaused(_: AVPictureInPictureController) -> Bool { false }
    func pictureInPictureController(_: AVPictureInPictureController, didTransitionToRenderSize _: CMVideoDimensions) {}
    func pictureInPictureController(_: AVPictureInPictureController, skipByInterval _: CMTime, completion: @escaping () -> Void) { completion() }
}

private extension UIColor {
    func blended(with other: UIColor, _ share: CGFloat) -> UIColor {
        func parts(_ color: UIColor) -> [CGFloat] {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            return [red, green, blue, alpha]
        }
        let mixed = zip(parts(self), parts(other)).map { $0 + ($1 - $0) * share }
        return UIColor(red: mixed[0], green: mixed[1], blue: mixed[2], alpha: mixed[3])
    }
}
