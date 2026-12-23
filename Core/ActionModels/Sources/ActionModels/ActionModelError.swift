// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation

/// Why a hosted action model produced no complete reply.
public enum ActionModelError: Error, Equatable, LocalizedError {
    /// The endpoint answered HTTP 429. `retryAfter` is how long it asked callers to wait, in
    /// seconds, when it said.
    case rateLimited(retryAfter: TimeInterval?, message: String)
    /// The endpoint answered with another non-success HTTP status.
    case http(status: Int, message: String)
    /// The reply did not finish within the configured timeout, in seconds.
    case timedOut(seconds: TimeInterval)
    /// The connection failed before or during the reply.
    case network(String)
    /// The stream reported an error, carried data that is not a chat-completions chunk, ended
    /// early, or was cut off by the token limit before any action.
    case badReply(String)

    /// The HTTP status, for `rateLimited` and `http`.
    public var status: Int? {
        switch self {
        case .rateLimited: 429
        case .http(let status, _): status
        default: nil
        }
    }

    /// What to do about it, in words fit to be shown and spoken.
    public var errorDescription: String? {
        switch self {
        case .rateLimited: "The AI service is limiting requests. Wait a moment, or check your limits in its console."
        case .http(401, _), .http(403, _): "The AI service refused your API key. Check it in Settings."
        case .http(402, _): "Your AI credit has run out. Add credit in the service’s console."
        case .http(_, let message) where message.localizedCaseInsensitiveContains("credit balance"):
            "Your AI credit has run out. Add credit in the service’s console."
        case .http(let status, _) where status >= 500: "The AI service is having trouble right now. Try again in a moment."
        case .http(_, let message): "The AI service refused the request: \(message)"
        case .timedOut: "The AI took too long to answer. Try again."
        case .network: "Can’t reach the AI service. Check your internet connection."
        case .badReply: "The AI gave an answer I couldn’t use. Try saying it another way."
        }
    }

    /// Exactly what happened, for the log.
    public var technical: String {
        switch self {
        case .rateLimited(let retryAfter, let message):
            "Rate limited (HTTP 429)\(retryAfter.map { ", retry after \(Int($0.rounded(.up))) s" } ?? ""): \(message)"
        case .http(let status, let message): "HTTP \(status): \(message)"
        case .timedOut(let seconds): "No complete reply within \(Int(seconds)) s"
        case .network(let reason): "Network error: \(reason)"
        case .badReply(let reason): "Bad reply: \(reason)"
        }
    }
}
