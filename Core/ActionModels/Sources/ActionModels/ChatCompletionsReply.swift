// Modified by the OmniDive project (2026) from DanielOu1208/stardive.
import Foundation
import StardiveProtocol

/// One streamed chat-completions reply, assembled from its SSE `data:` payloads: actions as
/// their lines complete, then the timing.
///
/// Answer text comes from `choices[].delta.content`. Reasoning text, in `delta.reasoning` or
/// `delta.reasoning_content`, counts as the first token but is never parsed for actions. A reply
/// without any action is an error: the prompt asks for at least one, and an empty answer would
/// only make the caller ask again.
struct ChatCompletionsReply {
    private let api: ChatCompletionsActionModel.API
    private let decoder = JSONDecoder()
    private var parser = ActionLineParser()
    private var receivedPayload = false
    private var firstToken: Duration?
    private var firstAction: Duration?
    private var promptTokens = 0
    private var completionTokens = 0
    private var cacheReads = 0
    private var cacheWrites = 0
    private var finishReason: String?
    /// The start of the answer text, for errors about it.
    private var answerStart = ""
    /// Whether the endpoint sent `[DONE]`, after which nothing more belongs to the reply.
    private(set) var isComplete = false

    init(api: ChatCompletionsActionModel.API = .chatCompletions) {
        self.api = api
    }

    /// Handles one payload that arrived `elapsed` after the request was sent and returns the
    /// actions whose lines it completed.
    mutating func receive(_ payload: String, at elapsed: Duration) throws -> [Action] {
        receivedPayload = true
        if payload.trimmingCharacters(in: .whitespaces) == "[DONE]" {
            isComplete = true
            return []
        }
        let chunk: Chunk
        do {
            if api == .claude {
                let event = try decoder.decode(ClaudeEvent.self, from: Data(payload.utf8))
                if event.type == "message_stop" { isComplete = true }
                chunk = event.chunk
            } else {
                chunk = try decoder.decode(Chunk.self, from: Data(payload.utf8))
            }
        } catch {
            throw ActionModelError.badReply("the stream sent something that is not a chat-completions chunk: \(payload.prefix(200))")
        }
        if let failure = chunk.error {
            throw failure.code == 429
                ? ActionModelError.rateLimited(retryAfter: nil, message: failure.message)
                : ActionModelError.badReply("the endpoint reported an error in the stream: \(failure.message)")
        }
        if let usage = chunk.usage {
            promptTokens = usage.promptTokens ?? promptTokens
            completionTokens = usage.completionTokens ?? completionTokens
            cacheReads = usage.cacheReads ?? cacheReads
            cacheWrites = usage.cacheWrites ?? cacheWrites
        }
        var actions: [Action] = []
        for choice in chunk.choices ?? [] {
            if let reason = choice.finishReason { finishReason = reason }
            if api == .claude, finishReason == "refusal" {
                throw ActionModelError.badReply("Claude declined this request")
            }
            let content = choice.delta?.content ?? ""
            let reasoning = choice.delta?.reasoning ?? choice.delta?.reasoningContent ?? ""
            if firstToken == nil, !content.isEmpty || !reasoning.isEmpty { firstToken = elapsed }
            if answerStart.count < 200 { answerStart += content.prefix(200 - answerStart.count) }
            actions += parser.feed(content)
        }
        if firstAction == nil, !actions.isEmpty { firstAction = elapsed }
        return actions
    }

    /// Ends the reply when the stream closes or sends `[DONE]`, `elapsed` after the request was
    /// sent. Returns the actions on the final unterminated line, if any, and the timing.
    ///
    /// A reply cut off by the token limit keeps the actions already emitted but drops its
    /// unfinished last line. This throws `ActionModelError.badReply` when the reply held no
    /// action at all, or the stream closed without `[DONE]` or a finish reason.
    mutating func finish(at elapsed: Duration) throws -> (actions: [Action], timing: ModelTiming) {
        guard receivedPayload else {
            throw ActionModelError.badReply("the endpoint closed the stream without sending any data")
        }
        var actions: [Action] = []
        if finishReason == "length" {
            guard firstAction != nil else {
                throw ActionModelError.badReply("the token limit (max_tokens) ended the reply before any action")
            }
        } else {
            guard isComplete || finishReason != nil else {
                throw ActionModelError.badReply("the stream ended before the reply was complete")
            }
            actions = parser.finish()
            if !actions.isEmpty, firstAction == nil { firstAction = elapsed }
            guard firstAction != nil else {
                let answer = answerStart.trimmingCharacters(in: .whitespacesAndNewlines)
                throw ActionModelError.badReply(answer.isEmpty ? "the model's answer was empty" : "the model's answer held no action: \(answer)")
            }
        }
        let timing = ModelTiming(
            firstTokenMs: milliseconds(firstToken ?? elapsed),
            firstActionMs: milliseconds(firstAction ?? elapsed),
            totalMs: milliseconds(elapsed),
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            cacheReads: cacheReads,
            cacheWrites: cacheWrites
        )
        return (actions, timing)
    }

    private func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }
}

/// The parts of a streamed chat-completions chunk that matter here.
private struct Chunk: Decodable {
    struct Choice: Decodable {
        var delta: Delta?
        var finishReason: String?

        enum CodingKeys: String, CodingKey {
            case delta
            case finishReason = "finish_reason"
        }
    }

    struct Delta: Decodable {
        var content: String?
        var reasoning: String?
        var reasoningContent: String?

        enum CodingKeys: String, CodingKey {
            case content, reasoning
            case reasoningContent = "reasoning_content"
        }
    }

    struct Usage: Decodable {
        var promptTokens: Int?
        var completionTokens: Int?
        /// Only Claude events fill these.
        var cacheReads: Int?
        var cacheWrites: Int?

        enum CodingKeys: String, CodingKey {
            case promptTokens = "prompt_tokens"
            case completionTokens = "completion_tokens"
        }
    }

    var choices: [Choice]?
    var usage: Usage?
    var error: StreamFailure?
}

/// An error object sent inside the stream: `{"error": {"message": "...", "code": 429}}`, or
/// just `{"error": "..."}`.
private struct StreamFailure: Decodable {
    var message: String
    var code: Int?

    private enum CodingKeys: String, CodingKey { case message, code }

    init(message: String, code: Int?) {
        self.message = message
        self.code = code
    }

    init(from decoder: Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            message = text
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? "no message"
        code = (try? container.decodeIfPresent(Int.self, forKey: .code))
            ?? (try? container.decodeIfPresent(String.self, forKey: .code)).flatMap { $0.flatMap(Int.init) }
    }
}

/// One event of a Claude Messages stream. Unknown event types carry nothing and are ignored.
private struct ClaudeEvent: Decodable {
    struct Delta: Decodable {
        var text: String?
        var stop_reason: String?
    }

    struct Usage: Decodable {
        var input_tokens: Int?
        var cache_creation_input_tokens: Int?
        var cache_read_input_tokens: Int?
        var output_tokens: Int?
    }

    struct Message: Decodable { var usage: Usage? }

    struct Failure: Decodable {
        var type: String
        var message: String
    }

    var type: String
    var delta: Delta?
    var message: Message?
    var usage: Usage?
    var error: Failure?

    /// The event as the chat-completions chunk that says the same.
    var chunk: Chunk {
        let usage = usage ?? message?.usage
        return Chunk(
            choices: delta.map { [.init(
                delta: .init(content: $0.text),
                finishReason: $0.stop_reason == "max_tokens" ? "length" : $0.stop_reason
            )] },
            usage: usage.map { usage in .init(
                promptTokens: usage.input_tokens.map {
                    $0 + (usage.cache_creation_input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0)
                },
                completionTokens: usage.output_tokens,
                cacheReads: usage.cache_read_input_tokens,
                cacheWrites: usage.cache_creation_input_tokens
            ) },
            error: error.map { StreamFailure(message: $0.message, code: $0.type == "rate_limit_error" ? 429 : nil) }
        )
    }
}
