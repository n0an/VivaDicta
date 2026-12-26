// Copyright © 2026 Anton Novoselov. All rights reserved.

import Foundation
import Networking
import os
import OAuth
import AICore

/// Client for OpenAI's backend API using OAuth tokens.
public enum OpenAIOAuthClient {
    private static let logger = Logger(aiProvidersCategory: "OpenAIOAuthClient")

    /// URL session used for all OpenAI OAuth API calls. Override only from tests.
    nonisolated(unsafe) static var networkService: any NetworkService = DefaultNetworkService(category: "AppClient")

    /// Originator header required by the Codex endpoint.
    private static let originator = "codex_cli_rs"

    /// Default model for OpenAI OAuth requests.
    ///
    /// Named explicitly rather than taken from `AIProvider.openAI.defaultModel`:
    /// the Codex endpoint serves a much narrower set than the API-key catalog,
    /// so a catalog bump could silently point OAuth at a model it cannot use.
    public static let defaultModel = "gpt-5.6-luna"

    /// Models the Codex endpoint actually serves, verified against it on
    /// 2026-08-27; the GPT-6 generation verified on 2026-09-28 and gpt-6.1-sol
    /// on 2026-10-03, the whole list re-checked on 2026-10-11 and gpt-6.1-terra
    /// on 2026-10-31 (an id it does not serve comes back as HTTP 400 "not
    /// supported when using Codex with a ChatGPT account").
    ///
    /// Verify with the request this client sends, not with the Codex CLI: the
    /// endpoint hides new models from CLI versions older than their launch, so
    /// an outdated CLI reports that same 400 for a model this client can use.
    ///
    /// This is deliberately *not* derived from `AIProvider.openAI.availableModels`.
    /// Codex serves the 5.5 generation upward and nothing else: gpt-5.4-nano,
    /// gpt-5-nano, gpt-4.1, gpt-4.1-mini, gpt-4o and gpt-4o-mini are all in the
    /// API-key catalog and all rejected here. So is gpt-5.3-codex-spark, despite
    /// being a Codex-only coding tier. gpt-5.4 and gpt-5.4-mini were served until
    /// ~2026-10 and now return the same 400.
    ///
    /// An unsupported selection falls back to `defaultModel`, so listing an id
    /// Codex does not serve only offers the user a picker entry that silently
    /// resolves elsewhere - which is exactly what happened while this list
    /// mirrored the catalog.
    public static let supportedModels: [String] = [
        "gpt-6.3-astra",
        "gpt-6.2-astra",
        "gpt-6.2-sol",
        "gpt-6-astra",
        "gpt-6.1-sol",
        "gpt-6.1-terra",
        "gpt-6-sol",
        "gpt-6-luna",
        "gpt-5.6-sol",
        "gpt-5.6-terra",
        "gpt-5.6-luna",
        "gpt-5.5"
    ]

    /// Returns the model to use for the Codex endpoint.
    /// Falls back to default if the requested model isn't supported.
    public static func resolveModel(_ requestedModel: String) -> String {
        if requestedModel.isEmpty {
            return defaultModel
        }
        if supportedModels.contains(requestedModel) {
            return requestedModel
        }
        return defaultModel
    }

    /// Sends a single-turn AI enhancement request via OpenAI's backend API.
    public static func enhance(
        text: String,
        systemPrompt: String,
        model: String,
        accessToken: String,
        accountId: String?,
        onPartialResult: (@MainActor (String) -> Void)? = nil
    ) async throws -> String {
        let effectiveModel = resolveModel(model)
        logger.logInfo("OpenAI OAuth: using model '\(effectiveModel)' (requested: '\(model)')")

        let requestBody: [String: Any] = [
            "model": effectiveModel,
            "instructions": systemPrompt,
            "input": [
                ["role": "user", "content": text]
            ],
            "store": false,
            "stream": true
        ]

        let request = try buildResponsesRequest(
            endpoint: OpenAIOAuthProvider.completionsEndpoint,
            accessToken: accessToken,
            accountId: accountId,
            body: requestBody,
            timeout: 60
        )

        return try await streamResponsesText(
            request: request,
            onPartialResult: onPartialResult
        )
    }

    /// Multi-turn streaming chat over the Codex Responses backend.
    ///
    /// - Parameter messages: conversation turns as `[{"role": "user"|"assistant", "content": "..."}]`.
    ///   System entries are ignored here; the system prompt goes into `instructions`.
    public static func chatStreaming(
        systemMessage: String,
        messages: [[String: String]],
        model: String,
        accessToken: String,
        accountId: String?,
        onPartialResponse: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        let effectiveModel = resolveModel(model)
        let inputItems = buildChatInputItems(messages: messages)
        logger.logInfo(
            "OpenAI OAuth chat: model='\(effectiveModel)' turns=\(inputItems.count) instructionsChars=\(systemMessage.count)"
        )

        let requestBody: [String: Any] = [
            "model": effectiveModel,
            "instructions": systemMessage,
            "input": inputItems,
            "store": false,
            "stream": true
        ]

        let request = try buildResponsesRequest(
            endpoint: OpenAIOAuthProvider.completionsEndpoint,
            accessToken: accessToken,
            accountId: accountId,
            body: requestBody,
            timeout: 300
        )

        let raw = try await streamResponsesText(
            request: request,
            onPartialResult: onPartialResponse
        )

        let filtered = AIEnhancementOutputFilter.filter(raw)
        if filtered != raw {
            await onPartialResponse(filtered)
        }
        return filtered
    }

    /// Multi-turn non-streaming chat. Implemented by buffering the streaming helper.
    public static func chat(
        systemMessage: String,
        messages: [[String: String]],
        model: String,
        accessToken: String,
        accountId: String?
    ) async throws -> String {
        try await chatStreaming(
            systemMessage: systemMessage,
            messages: messages,
            model: model,
            accessToken: accessToken,
            accountId: accountId,
            onPartialResponse: { _ in }
        )
    }

    /// Fetches available models from OpenAI's backend.
    public static func fetchModels(accessToken: String) async throws -> [String] {
        guard let url = URL(string: OpenAIOAuthProvider.modelsEndpoint) else {
            return [defaultModel]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue(originator, forHTTPHeaderField: "originator")
        request.timeoutInterval = 15

        let (data, httpResponse) = try await networkService.send(request, acceptableStatusCodes: Set<Int>.acceptAny)

        guard httpResponse.statusCode == 200 else {
            return [defaultModel]
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else {
            return [defaultModel]
        }

        let modelIds = models.compactMap { $0["id"] as? String ?? $0["model"] as? String }
        return modelIds.isEmpty ? [defaultModel] : modelIds
    }

    // MARK: - Private helpers

    private static func buildResponsesRequest(
        endpoint: String,
        accessToken: String,
        accountId: String?,
        body: [String: Any],
        timeout: TimeInterval
    ) throws -> URLRequest {
        guard let url = URL(string: endpoint) else {
            throw OAuthError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.addValue(originator, forHTTPHeaderField: "originator")
        request.addValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let accountId {
            request.addValue(accountId, forHTTPHeaderField: "chatgpt-account-id")
        }
        request.timeoutInterval = timeout
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return request
    }

    private static func streamResponsesText(
        request: URLRequest,
        onPartialResult: (@MainActor (String) -> Void)?
    ) async throws -> String {
        let (bytes, httpResponse) = try await networkService.bytes(for: request, acceptableStatusCodes: Set<Int>.acceptAny)

        guard httpResponse.statusCode == 200 else {
            var errorData = Data()
            for try await byte in bytes { errorData.append(byte) }
            let errorBody = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            logger.logError("OpenAI API error: HTTP \(httpResponse.statusCode) - \(errorBody)")
            // Only auth failures should trigger the API-key fallback in callers.
            // Rate limits and server errors are transient - surface them directly
            // so the user sees a meaningful message and their API key quota is
            // not silently burned on unrelated backend blips.
            switch httpResponse.statusCode {
            case 401, 403:
                throw OAuthError.tokenExchangeFailed("HTTP \(httpResponse.statusCode): \(errorBody)")
            case 429:
                throw EnhancementError.rateLimitExceeded
            case 500...599:
                throw EnhancementError.serverError
            default:
                throw EnhancementError.customError("OpenAI error (HTTP \(httpResponse.statusCode)): \(errorBody)")
            }
        }

        var result = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data: ") else { continue }
            let jsonStr = String(line.dropFirst(6))
            if jsonStr == "[DONE]" { break }

            guard let data = jsonStr.data(using: .utf8),
                  let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = event["type"] as? String else { continue }

            if type == "response.output_text.delta",
               let delta = event["delta"] as? String {
                result += delta
                if let onPartialResult {
                    await onPartialResult(result)
                }
            }
        }

        guard !result.isEmpty else {
            logger.logError("No output text received from OpenAI stream")
            throw OAuthError.invalidResponse
        }

        let finalResult = result.trimmingCharacters(in: .whitespacesAndNewlines)
        if let onPartialResult {
            await onPartialResult(finalResult)
        }

        return finalResult
    }

    /// Converts a flat `[{role, content}]` chat list into Codex-style `input` items.
    /// System entries are dropped - the system prompt must be sent as `instructions`.
    private static func buildChatInputItems(messages: [[String: String]]) -> [[String: Any]] {
        var items: [[String: Any]] = []
        for message in messages {
            guard let role = message["role"],
                  let content = message["content"],
                  !content.isEmpty,
                  role != "system" else {
                continue
            }

            let contentType = (role == "assistant") ? "output_text" : "input_text"

            items.append([
                "type": "message",
                "role": role,
                "content": [
                    ["type": contentType, "text": content]
                ]
            ])
        }
        return items
    }
}
