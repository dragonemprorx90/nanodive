// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation
import SonioxSpeech

enum KeyProvider: String, CaseIterable {
    case claude = "Claude"
    case openRouter = "OpenRouter"
    case soniox = "Soniox"
    case voiceServer = "My voice server"

    var account: SecretStore.Name {
        switch self {
        case .claude: .claude
        case .openRouter: .openrouter
        case .soniox: .soniox
        case .voiceServer: .voiceServer
        }
    }

    /// Where to get a key; the user's own server has no such page.
    var dashboard: URL? {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/keys")
        case .openRouter: URL(string: "https://openrouter.ai/settings/keys")
        case .soniox: URL(string: "https://console.soniox.com/")
        case .voiceServer: nil
        }
    }

    static func cleaned(_ input: String) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return value
    }

    func accepts(_ key: String) -> Bool { self != .voiceServer || VoiceServer(link: key) != nil }

    func request(key: String) -> URLRequest? {
        let endpoint: String
        switch self {
        case .claude: endpoint = "https://api.anthropic.com/v1/models"
        case .openRouter: endpoint = "https://openrouter.ai/api/v1/key"
        case .soniox: endpoint = "https://api.soniox.com/v1/models"
        case .voiceServer: return VoiceServer(link: key)?.healthRequest()
        }
        var request = URLRequest(url: URL(string: endpoint)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        if self == .claude {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        } else {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    enum Check: Equatable {
        case accepted, rejected, limited, unavailable, offline

        var message: String {
            switch self {
            case .accepted: "Connection successful. Key accepted."
            case .rejected: "Access denied. Check the key and its permissions."
            case .limited: "Too many requests. Try again later."
            case .unavailable: "Couldn’t verify this key. Try again later."
            case .offline: "Couldn’t connect. Check your internet connection."
            }
        }
    }

    /// For the user's own server, also names the address that was tested, never the key in its link.
    func message(for check: Check, key: String) -> String {
        guard self == .voiceServer, let link = URLComponents(string: key), let host = link.host else { return check.message }
        let address = (link.scheme ?? "http") + "://" + host + (link.port.map { ":\($0)" } ?? "")
        let advice = switch check {
        case .accepted: "Connection successful."
        case .offline where link.scheme == "http": "Couldn’t connect. An http:// link may need Tailscale on."
        case .offline: "Couldn’t connect. If you just turned Tailscale on or off, wait a minute and test again."
        case .unavailable: "The server refused this link. Check the key in it; after 5 wrong tries, wait an hour."
        case .rejected, .limited: check.message
        }
        return advice + "\nTested: " + address
    }

    func result(status: Int, data: Data) -> Check {
        switch status {
        case 401, 403: return .rejected
        case 429: return .limited
        case 200:
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let valid = switch self {
            case .claude: json?["data"] is [[String: Any]]
            case .openRouter: json?["data"] is [String: Any]
            case .soniox: json?["models"] is [[String: Any]]
            case .voiceServer: json?["ok"] as? Bool == true
            }
            return valid ? .accepted : .unavailable
        default: return .unavailable
        }
    }

    func check(key: String) async -> Check {
        guard let request = request(key: key) else { return .rejected }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request, delegate: NoRedirects())
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            return result(status: http.statusCode, data: data)
        } catch {
            if !Task.isCancelled { Problems.add("\(rawValue) test: \(error.localizedDescription) (\((error as NSError).code))") }
            return .offline
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
