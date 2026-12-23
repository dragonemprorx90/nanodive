import AVFoundation
import SwiftUI
import UIKit

/// The eye of the voice screen.
@MainActor
final class EyeScreen {
    typealias Phase = StardiveActivityAttributes.Phase

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    }

    let view = LayerView()
    var level: Float = 0
    var phase = Phase.listening
    private var layer: AVSampleBufferDisplayLayer { view.layer as! AVSampleBufferDisplayLayer }
    private var timer: Timer?
    private var art = EyeArtwork(size: .zero)
    private var started = 0.0

    func start(eye: EyeStyle) {
        stop()
        art.eye = eye
        art.tint = eye.tint
        started = CACurrentMediaTime()
        art.size = CGSize(width: 360, height: 360)
        layer.videoGravity = .resizeAspect
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard UIApplication.shared.applicationState == .active else { return }
        let now = CACurrentMediaTime()
        art.tint = art.tint.blended(with: phase == .listening ? art.eye.tint : UIColor(phase.color(art.eye.theme)), 0.15)
        // The eye opens when a session starts.
        let shut = 1 - min(1, max(0, (now - started - 0.25) / 0.7))
        art.opened = 1 - shut * shut * shut
        // Normal speech is only about 0.2; the root lifts it. It fades slowly, so words run together.
        let loud = CGFloat(max(0, level - 0.03)).squareRoot()
        art.level += (loud - art.level) * (loud > art.level ? 0.4 : 0.08)
        // Turns faster the louder you talk.
        art.turn += min(now - art.time, 0.1) * (0.8 + Double(min(1, art.level)) * 6)
        art.time = now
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
