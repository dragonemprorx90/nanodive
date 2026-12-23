import AVFoundation
import CoreImage
import ImageIO
import SwiftUI
import UIKit

/// The phone's camera on the voice screen. While it is on, each look at the screen carries a photo, so the user
/// can ask about what is in front of them. Nothing is saved. From iOS 18 the voip background mode
/// lets it go on behind other apps; where iOS pauses it anyway, looks go without a photo.
@MainActor
final class Camera: ObservableObject {
    @Published private(set) var isOn = false
    /// Shown until the user says something else.
    @Published var problem = ""
    @Published private(set) var isFront = false
    @Published private(set) var isLit = false
    let session = AVCaptureSession()
    private var errors: NSObjectProtocol?
    private let frames = Frames()
    private let queue = DispatchQueue(label: "omnidive.camera")

    func toggle() async {
        if isOn { stop() } else { await start() }
    }

    func start() async {
        guard !isOn else { return }
        problem = ""
        // iOS neither asks nor starts a camera for an app that is still on its way to the front.
        for _ in 0..<30 where UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(100)) }
        guard !isOn else { return }
        guard UIApplication.shared.applicationState == .active else { return fail("Open OmniDive to turn the camera on.") }
        isOn = true
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            return fail(AVCaptureDevice.authorizationStatus(for: .video) == .restricted
                ? "Screen Time blocks the camera. Allow it in Settings › Screen Time › Content & Privacy Restrictions."
                : "Camera access is off. Turn it on in Settings › Apps › OmniDive.")
        }
        if isOn { configure() }
    }

    private func fail(_ reason: String) {
        stop()
        problem = reason
        Problems.add("Camera: \(reason)")
    }

    init() {
        // Says why, instead of a black picture.
        errors = NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? NSError
            MainActor.assumeIsolated {
                guard let self, self.isOn else { return }
                self.fail("The camera stopped: \(error?.localizedDescription ?? "no reason given") (\(error?.code ?? 0))")
            }
        }
    }

    func stop() {
        guard isOn else { return }
        isOn = false
        isLit = false
        frames.clear()
        queue.async { [session] in session.stopRunning() }
    }

    func flip() {
        guard isOn else { return }
        isFront.toggle()
        isLit = false
        frames.clear()
        configure()
    }

    /// The light for dark places. The front camera has none, and a hot phone refuses it.
    func toggleLight() {
        guard isOn, !isFront, let device = AVCaptureDevice.default(for: .video), device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        if isLit { device.torchMode = .off } else if (try? device.setTorchModeOn(level: 1)) == nil { return }
        isLit.toggle()
    }

    /// The latest frame, or nil when the camera is off or iOS has paused it.
    func photo() -> Data? { isOn ? frames.jpeg() : nil }

    private func configure() {
        queue.async { [session, frames, queue, isFront] in
            session.beginConfiguration()
            // The microphone and spoken replies own the audio session.
            session.automaticallyConfiguresApplicationAudioSession = false
            session.sessionPreset = .hd1280x720
            if session.isMultitaskingCameraAccessSupported, !session.isMultitaskingCameraAccessEnabled { session.isMultitaskingCameraAccessEnabled = true }
            session.inputs.forEach(session.removeInput)
            session.outputs.forEach(session.removeOutput)
            let output = AVCaptureVideoDataOutput()
            output.setSampleBufferDelegate(frames, queue: queue)
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: isFront ? .front : .back),
                  let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in self?.fail("The camera isn’t available. Close other apps that use it, then try again.") }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            session.commitConfiguration()
            session.startRunning()
        }
    }

    /// Keeps only the newest frame; it becomes a JPEG when the model needs one.
    private final class Frames: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var latest: (pixels: CVPixelBuffer, at: ContinuousClock.Instant)?
        private let context = CIContext()

        func captureOutput(_: AVCaptureOutput, didOutput sample: CMSampleBuffer, from _: AVCaptureConnection) {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
            lock.withLock { latest = (pixels, .now) }
        }

        func clear() { lock.withLock { latest = nil } }

        func jpeg() -> Data? {
            // An old frame means the camera is paused: better none than a wrong one.
            guard let latest = lock.withLock({ latest }), .now - latest.at < .seconds(1) else { return nil }
            return context.jpegRepresentation(of: CIImage(cvPixelBuffer: latest.pixels), colorSpace: CGColorSpaceCreateDeviceRGB(),
                                              options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.6])
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        let layer = view.layer as? AVCaptureVideoPreviewLayer
        layer?.session = session
        layer?.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_: LayerView, context: Context) {}
}
