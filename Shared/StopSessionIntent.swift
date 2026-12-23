// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import AppIntents
import Foundation

extension Notification.Name {
    static let stardiveStopRequested = Notification.Name("stardive.stopRequested")
    static let stardiveCameraRequested = Notification.Name("stardive.cameraRequested")
    static let stardiveCancelRequested = Notification.Name("stardive.cancelRequested")
}

/// The Stop button in the Dynamic Island. A LiveActivityIntent runs in the app's process, so
/// posting here reaches the running session without bringing the app to the front.
struct StopSessionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop OmniDive"
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .stardiveStopRequested, object: nil)
        return .result()
    }
}

/// The Cancel button shown while a risky action counts down.
struct CancelConfirmationIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Cancel OmniDive Action"
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .stardiveCancelRequested, object: nil)
        return .result()
    }
}

/// The camera button: opens OmniDive with the camera on, because iOS only lets an app in front start it.
struct OpenCameraIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Show OmniDive Something"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .stardiveCameraRequested, object: nil)
        return .result()
    }
}
