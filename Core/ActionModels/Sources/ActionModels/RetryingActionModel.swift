// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation
import StardiveProtocol

/// Asks `model` again when its reply held no action.
///
/// A fast model that sometimes answers with nothing (inkling-2-small does on about one look in
/// six) is still quicker asked twice than a slower model asked once. Only `badReply` failures
/// before the first action are retried: rate limits, timeouts and network errors go straight
/// to the caller, which may fall back to another model. With `retriesOutages`, for a model that has
/// no other to fall back to, a short outage is waited out once too. The events, including `.finished`, are
/// those of the attempt that answered.
public struct RetryingActionModel: ActionModel {
    public let model: any ActionModel
    /// Extra attempts after the first.
    public let retries: Int
    private let retriesOutages: Bool
    private let pause: Duration

    public var name: String { model.name }

    public init(_ model: any ActionModel, retries: Int = 1, retriesOutages: Bool = false, pause: Duration = .milliseconds(700)) {
        self.model = model
        self.retries = max(0, retries)
        self.retriesOutages = retriesOutages
        self.pause = pause
    }

    public func actions(for request: ModelRequest) -> AsyncThrowingStream<ModelEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ request: ModelRequest, emit: (ModelEvent) -> Void) async throws {
        var attempt = 0
        while true {
            var emittedAction = false
            do {
                for try await event in model.actions(for: request) {
                    if case .action = event { emittedAction = true }
                    emit(event)
                }
                try Task.checkCancellation()
                return
            } catch let error as ActionModelError {
                let outage = isOutage(error)
                guard !emittedAction, attempt < retries, !Task.isCancelled, outage || error.isBadReply else { throw error }
                attempt += 1
                if outage { try await Task.sleep(for: pause) }
            }
        }
    }

    private func isOutage(_ error: ActionModelError) -> Bool {
        guard retriesOutages else { return false }
        return switch error {
        case .network: true
        case .http(let status, _): status >= 500
        case .rateLimited(let retryAfter, _): (retryAfter ?? 0) <= 1
        case .timedOut, .badReply: false
        }
    }
}

private extension ActionModelError {
    var isBadReply: Bool { if case .badReply = self { true } else { false } }
}
