//
//  AIProvider.swift
//  VivaDicta
//
//  Created by Anton Novoselov on 2025.09.12
//

import Foundation

public enum AIProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    public var id: Self { self }

    case apple
    case cerebras
    case groq
    case gemini
    case anthropic
    case openAI
    case openRouter
    case grok
    case elevenLabs
    case deepgram
    case mistral
    case soniox
    case gladia
    case speechmatics
    case cohere
    case cartesia
    case assemblyAI
    case zai
    case kimi
    case minimax
    case vercelAIGateway
    case opencodeZen
    case opencodeGo
    case huggingFace
    case copilot
    case ollama
    case ollamaCloud
    case customOpenAI
    /// Unified on-device provider: covers both the LiteRT Gemma models and the
    /// MLX models. The runtime is chosen from the selected model id.
    case local

    public var displayName: String {
        switch self {
        case .apple:
            "Apple"
        case .cerebras:
            "Cerebras"
        case .openAI:
            "OpenAI"
        case .groq:
            "Groq"
        case .elevenLabs:
            "ElevenLabs"
        case .deepgram:
            "Deepgram"
        case .mistral:
            "Mistral"
        case .gemini:
            "Gemini"
        case .soniox:
            "Soniox"
        case .gladia:
            "Gladia"
        case .speechmatics:
            "Speechmatics"
        case .cohere:
            "Cohere"
        case .cartesia:
            "Cartesia"
        case .assemblyAI:
            "AssemblyAI"
        case .anthropic:
            "Anthropic"
        case .openRouter:
            "OpenRouter"
        case .grok:
            "Grok (x.ai)"
        case .zai:
            "Z.AI"
        case .kimi:
            "Kimi (Moonshot)"
        case .minimax:
            "MiniMax"
        case .vercelAIGateway:
            "Vercel AI Gateway"
        case .opencodeZen:
            "OpenCode Zen"
        case .opencodeGo:
            "OpenCode Go"
        case .huggingFace:
            "HuggingFace"
        case .copilot:
            "GitHub Copilot"
        case .ollama:
            "Ollama"
        case .ollamaCloud:
            "Ollama Cloud"
        case .customOpenAI:
            "Custom"
        case .local:
            "Local"
        }
    }

    /// Returns the icon name for this provider (SF Symbol for Apple, asset name for others)
    public var iconName: String? {
        switch self {
        case .apple:
            nil // Use SF Symbol "apple.logo" directly in view
        case .anthropic:
            "anthropic"
        case .openAI:
            "openai"
        case .gemini:
            "gemini"
        case .groq:
            "groq"
        case .mistral:
            "mistral"
        case .cerebras:
            "cerebras"
        case .grok:
            "grok"
        case .zai:
            "zai"
        case .kimi:
            "moonshot"
        case .minimax:
            "minimax-color"
        case .openRouter:
            "openrouter"
        case .elevenLabs:
            "elevenlabs"
        case .deepgram:
            "deepgram"
        case .soniox:
            "soniox"
        case .gladia:
            "gladia"
        case .speechmatics:
            "speechmatics"
        case .cohere:
            "cohere-color"
        case .cartesia:
            "cartesia"
        case .assemblyAI:
            "assemblyai-color"
        case .vercelAIGateway:
            "vercel"
        case .opencodeZen, .opencodeGo:
            "opencode"
        case .huggingFace:
            "huggingface-color"
        case .copilot:
            "githubcopilot"
        case .ollama:
            "ollama"
        case .ollamaCloud:
            "ollama"
        case .customOpenAI:
            nil // Use SF Symbol "server.rack" directly in view
        case .local:
            nil // Per-model assets / cpu symbol used directly in the cards (on-device)
        }
    }

    /// Returns true if this provider uses an SF Symbol instead of an asset
    public var usesSFSymbol: Bool {
        self == .apple || self == .customOpenAI || self == .local
    }

    /// Returns true when the selected model can stream text responses incrementally.
    public func supportsResponseStreaming(model: String) -> Bool {
        switch self {
        case .apple,
             .anthropic,
             .cerebras,
             .copilot,
             .groq,
             .gemini,
             .openAI,
             .openRouter,
             .grok,
             .mistral,
             .zai,
             .kimi,
             .minimax,
             .vercelAIGateway,
             .opencodeZen,
             .opencodeGo,
             .huggingFace,
             .ollama,
             .ollamaCloud,
             .customOpenAI,
             .local:
            true
        default:
            false
        }
    }

    /// URL to obtain an API key for this provider.
    public var apiKeyURL: URL? {
        switch self {
        case .groq: URL(string: "https://console.groq.com/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .gemini: URL(string: "https://makersuite.google.com/app/apikey")
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .mistral: URL(string: "https://console.mistral.ai/api-keys")
        case .elevenLabs: URL(string: "https://elevenlabs.io/speech-synthesis")
        case .deepgram: URL(string: "https://console.deepgram.com/api-keys")
        case .soniox: URL(string: "https://console.soniox.com/")
        case .gladia: URL(string: "https://app.gladia.io/api-keys")
        case .speechmatics: URL(string: "https://portal.speechmatics.com/manage-access/")
        case .openRouter: URL(string: "https://openrouter.ai/keys")
        case .cerebras: URL(string: "https://cloud.cerebras.ai/")
        case .grok: URL(string: "https://console.x.ai/")
        case .vercelAIGateway: URL(string: "https://vercel.com/account/tokens")
        case .opencodeZen, .opencodeGo: URL(string: "https://opencode.ai/auth")
        case .huggingFace: URL(string: "https://huggingface.co/settings/tokens")
        case .zai: URL(string: "https://open.z.ai/")
        case .kimi: URL(string: "https://platform.moonshot.cn/console/api-keys")
        case .minimax: URL(string: "https://platform.minimax.io/user-center/basic-information/interface-key")
        case .cohere: URL(string: "https://dashboard.cohere.com/api-keys")
        case .cartesia: URL(string: "https://play.cartesia.ai/keys")
        case .assemblyAI: URL(string: "https://www.assemblyai.com/app/api-keys")
        case .ollamaCloud: URL(string: "https://ollama.com/settings/keys")
        default: nil
        }
    }

    /// Returns true if this provider requires an API key
    /// Note: customOpenAI doesn't require API key through the standard flow - it's handled separately
    public var requiresAPIKey: Bool {
        self != .apple && self != .ollama && self != .customOpenAI && self != .copilot && self != .local
    }

    /// Cloud-based AI providers (require API key, network connection)
    /// Note: Ollama and customOpenAI are included here for UI purposes but don't require API key through standard flow
    public static let cloudProviders: [AIProvider] = [
        .openAI,
        .cerebras,
        .ollamaCloud,
        .mistral,
        .grok,
        .groq,
        .anthropic,
        .gemini,
        .copilot,
        .huggingFace,
        .opencodeGo,
        .opencodeZen,
        .openRouter,
        .vercelAIGateway,
        .zai,
        .kimi,
        .minimax,
        .ollama,
        .customOpenAI]

    /// Cloud providers eligible to act as a reminder extractor.
    ///
    /// Excludes Ollama Cloud: reminder extraction relies on structured
    /// (`json_schema`) outputs, which Ollama Cloud does not support
    /// (https://docs.ollama.com/capabilities/structured-outputs). Local Ollama
    /// does support them, so it stays eligible.
    ///
    /// Also excludes OpenCode Zen and OpenCode Go: their open-weight models reject
    /// `json_schema` response formats ("This response_format type is unavailable
    /// now", verified 2026-06-19 on Zen), so the structured reminder extraction
    /// would fail on the models most OpenCode users run. Go routes through the same
    /// OpenCode gateway with the same open-weight model family, so it is excluded
    /// for the same reason.
    public static let reminderExtractorCloudProviders: [AIProvider] =
        cloudProviders.filter { $0 != .ollamaCloud && $0 != .opencodeZen && $0 != .opencodeGo }

    /// Local AI providers that run on-device or local network (no API key needed)
    public static let localProviders: [AIProvider] = [
        .apple,
        .local,
        .ollama]

    /// All general-purpose AI providers including on-device and local
    public static let generalProviders: [AIProvider] = [
        .apple,
        .local,
        .ollama,
        .ollamaCloud,
        .customOpenAI,
        .anthropic,
        .openAI,
        .gemini,
        .copilot,
        .groq,
        .mistral,
        .cerebras,
        .grok,
        .zai,
        .kimi,
        .minimax,
        .openRouter,
        .vercelAIGateway,
        .opencodeZen,
        .opencodeGo,
        .huggingFace]

    public var baseURL: String {
        switch self {
        case .apple:
            return "" // On-device, no URL needed
        case .cerebras:
            return "https://api.cerebras.ai/v1/chat/completions"
        case .groq:
            return "https://api.groq.com/openai/v1/chat/completions"
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        case .anthropic:
            return "https://api.anthropic.com/v1/messages"
        case .openAI:
            return "https://api.openai.com/v1/chat/completions"
        case .openRouter:
            return "https://openrouter.ai/api/v1/chat/completions"
        case .grok:
            return "https://api.x.ai/v1/chat/completions"
        case .zai:
            return "https://api.z.ai/api/paas/v4/chat/completions"
        case .kimi:
            return "https://api.moonshot.ai/v1/chat/completions"
        case .minimax:
            return "https://api.minimax.io/v1/chat/completions"
        case .elevenLabs:
            return "https://api.elevenlabs.io/v1/speech-to-text"
        case .deepgram:
            return "https://api.deepgram.com/v1/listen"
        case .mistral:
            return "https://api.mistral.ai/v1/chat/completions"
        case .soniox:
            return "https://api.soniox.com/v1"
        case .gladia:
            return "https://api.gladia.io/v2"
        case .speechmatics:
            return "https://asr.api.speechmatics.com/v2"
        case .cohere:
            return "https://api.cohere.com/v2"
        case .cartesia:
            return "https://api.cartesia.ai"
        case .assemblyAI:
            return "https://api.assemblyai.com/v2"
        case .vercelAIGateway:
            return "https://ai-gateway.vercel.sh/v1/chat/completions"
        case .opencodeZen:
            return "https://opencode.ai/zen/v1/chat/completions"
        case .opencodeGo:
            return "https://opencode.ai/zen/go/v1/chat/completions"
        case .huggingFace:
            return "https://router.huggingface.co/v1/chat/completions"
        case .copilot:
            return "https://api.individual.githubcopilot.com/chat/completions"
        case .ollama:
            return "" // URL is configurable, stored in UserDefaults
        case .ollamaCloud:
            return "https://ollama.com/v1/chat/completions"
        case .customOpenAI:
            return "" // URL is configurable, stored in UserDefaults
        case .local:
            return "" // On-device, no URL needed
        }
    }

    /// Default Ollama server URL
    public static let ollamaDefaultServerURL = "http://host:11434"

    public var defaultModel: String {
        switch self {
        case .apple:
            return "foundation-model"
        case .cerebras:
            // Cerebras pulled gemma-4-31b from its public endpoints on
            // 2026-09-03 and names qwen-3.8-27b as the replacement, so the
            // default moves ahead of the removal rather than after it.
            // Measured 2026-09-08: qwen-3.8-27b scored 9.1 at 0.32s against
            // gpt-oss-120b's 8.8 at 0.31s, winning on list formatting and
            // losing only the no-"ё" rule, which gpt-oss-120b also drops.
            return "qwen-3.8-27b"
        case .groq:
            return "openai/gpt-oss-120b"
        case .gemini:
            return "gemini-3.8-flash"
        case .anthropic:
            return "claude-sonnet-5"
        case .openAI:
            return "gpt-5.6-terra"
        case .grok:
            // Not the flagship: enhancement is a cleanup task, and this scored
            // the same as grok-4.6 (9.6) on a cleanup eval at 1.1s against
            // 5.2s. See `ReasoningConfig.grokMinimalReasoningModels`.
            return "grok-4.20-non-reasoning"
        case .zai:
            return "glm-5.2"
        case .kimi:
            return "kimi-k3"
        case .minimax:
            return "MiniMax-M3"
        case .elevenLabs:
            return "scribe_v3"
        case .deepgram:
            return "whisper-1"
        case .mistral:
            return "mistral-large-latest"
        case .openRouter:
            return "openai/gpt-oss-120b"
        case .soniox:
            return "stt-async-v6"
        case .gladia:
            return "solaria-1"
        case .speechmatics:
            return "speechmatics-batch-v2"
        case .cohere:
            return "cohere-transcribe-03-2026"
        case .cartesia:
            return "ink-whisper"
        case .assemblyAI:
            return "universal-3-5-pro"
        case .vercelAIGateway:
            // Note: Vercel AI Gateway uses "provider/model" format with dots for versions
            // (e.g., "claude-sonnet-4.6") unlike direct Anthropic API which uses hyphens
            // (e.g., "claude-sonnet-4-6"). Models are fetched dynamically, so this must
            // match Vercel's actual naming convention.
            return "anthropic/claude-sonnet-4.6"
        case .opencodeZen:
            // Zen has no free tier for third-party apps any more (see
            // `opencodeZenFreeModels`), so the default is the cheapest fast
            // paid model. Key checks use the model listing, not this model.
            return "deepseek-v4.1-flash"
        case .opencodeGo:
            // Fast, and answers on a fresh key. The DeepSeek v4 builds that used
            // to sit here now return 403 RegionError until the workspace opts
            // into China hosting, so they cannot be the default.
            // See `opencodeGoModels`.
            return "qwen3.8-max"
        case .huggingFace:
            return "openai/gpt-oss-120b"
        case .copilot:
            return "gpt-4o"
        case .ollama:
            return "llama3.2"
        case .ollamaCloud:
            return "gpt-oss:120b"
        case .customOpenAI:
            return "" // Model is configurable, stored in UserDefaults
        case .local:
            return "qwen3.5-2b-mlx"
        }
    }

    // MARK: - Keychain

    /// Keychain account name for this provider's API key.
    /// Must match the macOS app's `APIKeyManager` key identifiers for iCloud Keychain sync.
    public var keychainKey: String {
        switch self {
        case .cerebras: "cerebrasAPIKey"
        case .groq: "groqAPIKey"
        case .gemini: "geminiAPIKey"
        case .anthropic: "anthropicAPIKey"
        case .openAI: "openAIAPIKey"
        case .openRouter: "openRouterAPIKey"
        case .grok: "grokAPIKey"
        case .zai: "zaiAPIKey"
        case .kimi: "kimiAPIKey"
        case .minimax: "minimaxAPIKey"
        case .elevenLabs: "elevenLabsAPIKey"
        case .deepgram: "deepgramAPIKey"
        case .mistral: "mistralAPIKey"
        case .soniox: "sonioxAPIKey"
        case .gladia: "gladiaAPIKey"
        case .speechmatics: "speechmaticsAPIKey"
        case .cohere: "cohereAPIKey"
        case .cartesia: "cartesiaAPIKey"
        case .assemblyAI: "assemblyaiAPIKey"
        case .vercelAIGateway: "vercelAIGatewayAPIKey"
        // OpenCode Go shares the single OpenCode auth key with Zen: users enter
        // the Zen key once and Go works. Must match the macOS app for iCloud
        // Keychain sync, so do NOT introduce a separate key.
        case .opencodeZen, .opencodeGo: "opencodeZenAPIKey"
        case .huggingFace: "huggingFaceAPIKey"
        case .customOpenAI: "customOpenAIAPIKey"
        case .ollamaCloud: "ollamaCloudAPIKey"
        case .apple, .ollama, .copilot, .local: ""
        }
    }

    /// Chat models that providers retired or scheduled for shutdown, mapped to
    /// their provider-recommended replacements. Saved mode selections may still
    /// carry the old id; normalize before binding a model into a request so
    /// those modes keep working after the provider-side shutdown.
    ///
    /// Scoped per provider so passthrough routes (custom endpoints, OpenRouter,
    /// Ollama, ...) are never rewritten - an id retired on one provider can be
    /// legitimately served by a user-configured endpoint.
    public static let retiredModelReplacements: [AIProvider: [String: String]] = [
        // qwen3-32b shut down 2026-07-17; Llama 3.x shut down 2026-08-16.
        // qwen3.6-27b is still served, but its on-demand output cap is 1000
        // tokens per minute - below what a single enhancement requests - so
        // every call 429s. Measured 2026-09-12; qwen3.8-27b has no such cap.
        .groq: [
            "qwen/qwen3-32b": "openai/gpt-oss-120b",
            "qwen/qwen3.6-27b": "qwen/qwen3.8-27b",
            "llama-3.1-8b-instant": "openai/gpt-oss-20b",
            "llama-3.3-70b-versatile": "openai/gpt-oss-120b"
        ],
        // gpt-5.1 and gpt-4.1-nano shut down 2026-07-23; gpt-5.2 is deprecated.
        // gpt-5, gpt-5-mini and gpt-5-nano shut down 2026-12-11; gpt-4o,
        // gpt-4o-mini, gpt-4.1 and gpt-4.1-mini shut down 2027-01-14
        // (OpenAI names gpt-6-luna as their replacement). gpt-5 and gpt-5-mini
        // follow the macOS app's mapping.
        .openAI: [
            "gpt-5.1": "gpt-5.5",
            "gpt-5.2": "gpt-5.5",
            "gpt-4.1-nano": "gpt-5.4-nano",
            "gpt-5": "gpt-5.6-sol",
            "gpt-5-mini": "gpt-5.6-terra",
            "gpt-5-nano": "gpt-6-luna",
            "gpt-4.1": "gpt-6-luna",
            "gpt-4.1-mini": "gpt-6-luna",
            "gpt-4o": "gpt-6-luna",
            "gpt-4o-mini": "gpt-6-luna"
        ],
        // llama3.1-8b was removed from the public catalog;
        // zai-glm-4.7 is deprecated from 2026-08-17;
        // gemma-4-31b left the public endpoints on 2026-09-03 and stopped
        // answering entirely by 2026-09-12 - Cerebras names qwen-3.8-27b as
        // its replacement, which is also our default for this provider.
        .cerebras: [
            "llama3.1-8b": "gpt-oss-120b",
            "zai-glm-4.7": "gpt-oss-120b",
            "gemma-4-31b": "qwen-3.8-27b"
        ],
        // kimi-k2.5 is closed to new users and sunsets 2026-08-31
        .kimi: [
            "kimi-k2.5": "kimi-k2.6"
        ],
        // Not retired by Google - dropped by us. Measured 2026-08-26 it does not
        // clean a transcript at all: it invents <CLIPBOARD_CONTEXT> and
        // <CUSTOM_VOCABULARY> blocks and returns those, which the output filter
        // cannot unwrap because they are siblings rather than one enclosing tag.
        .gemini: [
            "gemini-2.5-flash-lite": "gemini-3.5-flash-lite"
        ],
        // Ollama publishes the nano build tagged; the bare name 404s.
        .ollamaCloud: [
            "nemotron-3-nano": "nemotron-3-nano:30b"
        ]
    ]

    /// Maps a retired model id on `provider` to its replacement; unknown ids
    /// and providers without retirements pass through.
    public static func normalizedModel(_ model: String, for provider: AIProvider) -> String {
        if let replacement = retiredModelReplacements[provider]?[model] {
            return replacement
        }
        return model
    }

    public var availableModels: [String] {
        switch self {
        case .apple:
            return ["foundation-model"]
        case .cerebras:
            // zai-glm-4.7 and gemma-4-31b are both retired here; legacy
            // selections are mapped forward via `retiredModelReplacements`.
            return [
                "qwen-3.8-27b",
                "gpt-oss-120b"
            ]
        case .groq:
            // Groq retired the Llama 3.x and qwen3-32b models in mid-2026, and
            // qwen3.6-27b is unusable on the on-demand tier; legacy selections
            // are mapped forward via `retiredModelReplacements`.
            return [
                "openai/gpt-oss-120b",
                "openai/gpt-oss-20b",
                "qwen/qwen3.8-27b"
            ]
        case .gemini:
            return [
                "gemini-4-neon",
                "gemini-4-carbon",
                "gemini-4-argon",
                "gemini-helium",
                "gemini-4-hydrogen",
                "gemini-3.8-flash",
                "gemini-3.7-flash",
                "gemini-3.6-flash",
                "gemini-3.1-pro-preview",
                "gemini-3.5-flash",
                "gemini-3-flash-preview",
                "gemini-3.5-flash-lite",
                "gemini-3.1-flash-lite",
                "gemini-2.5-pro",
                "gemini-2.5-flash",
            ]
        case .anthropic:
            // The Fable tier is the top capability tier; it always thinks and
            // rejects an explicit `thinking: disabled`. We never send a thinking
            // parameter, so it works as-is - AnthropicService already skips the
            // leading thinking block when reading the response.
            return [
                "claude-fable-5-1",
                "claude-fable-5",
                "claude-opus-5-5",
                "claude-opus-5",
                "claude-opus-4-8",
                "claude-opus-4-7",
                "claude-opus-4-6",
                "claude-sonnet-5-5",
                "claude-sonnet-5",
                "claude-sonnet-4-6",
                "claude-sonnet-4-5",
                "claude-haiku-5-5",
                "claude-haiku-4-5"
            ]
        case .openAI:
            // gpt-5.1, gpt-5.2, gpt-4.1-nano, the gpt-5 generation and the
            // gpt-4o / gpt-4.1 families are deprecated/shutting down;
            // legacy selections are mapped forward via `retiredModelReplacements`.
            return [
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
                "gpt-5.5",
                "gpt-5.4",
                "gpt-5.4-mini",
                "gpt-5.4-nano"
            ]
        case .grok:
            // grok-4.20-non-reasoning leads because it is the default: measured
            // 2026-08-26 it matched the flagship on a cleanup eval (9.6) at a
            // fifth of the latency, and enhancement gains nothing from
            // reasoning. The flagships follow for anyone who wants them.
            //
            // No multi-agent build: xAI answers `Multi Agent requests are not
            // allowed on chat completions`, so it can never serve enhancement.
            return [
                "grok-4.20-non-reasoning",
                "grok-4.7",
                "grok-4.6",
                "grok-4.5",
                "grok-4.3",
                "grok-4.20-reasoning",
                "grok-build-0.1"
            ]
        case .zai:
            return [
                "glm-5.3",
                "glm-5.3-flash",
                "glm-5.2",
                "glm-5.1",
                "glm-5-turbo",
                "glm-5",
                "glm-4.7",
                "glm-4.6"
            ]
        case .kimi:
            // kimi-k2.5 closed to new users and sunsets 2026-08-31; legacy
            // selections are mapped forward via `retiredModelReplacements`.
            return [
                "kimi-k3",
                "kimi-k2.7-code",
                "kimi-k2.7-code-highspeed",
                "kimi-k2.6",
                "moonshot-v1-128k",
                "moonshot-v1-32k",
                "moonshot-v1-8k"
            ]
        case .minimax:
            return [
                "MiniMax-M3",
                "MiniMax-M2.7",
                "MiniMax-M2.7-highspeed",
                "MiniMax-M2.5",
                "MiniMax-M2.5-highspeed",
                "MiniMax-M2.1",
                "MiniMax-M2.1-highspeed",
                "MiniMax-M2"
            ]
        case .elevenLabs:
            return []
        case .deepgram:
            return []
        case .mistral:
            return [
                "mistral-large-latest",
                "mistral-medium-latest",
                "mistral-small-latest"
            ]
        case .soniox:
            return []
        case .gladia:
            return [] // Transcription-only provider, no chat models
        case .speechmatics:
            return [] // Transcription-only provider, no chat models
        case .cohere:
            return [] // Transcription-only provider, no chat models
        case .cartesia:
            return [] // Transcription-only provider, no chat models
        case .assemblyAI:
            return [] // Transcription-only provider, no chat models
        case .openRouter:
            return []
        case .vercelAIGateway:
            return []
        case .opencodeZen:
            // Curated OpenCode Zen catalog: free models first (none today), then
            // the pay-as-you-go models. Tier classification lives in
            // `opencodeZenFreeModels` / `opencodeZenPaidModels` below.
            return Self.opencodeZenFreeModels + Self.opencodeZenPaidModels
        case .opencodeGo:
            // OpenAI-compatible models included with the OpenCode Go subscription.
            // See `opencodeGoModels`.
            return Self.opencodeGoModels
        case .huggingFace:
            return []
        case .copilot:
            return [] // Models are fetched dynamically from Copilot API
        case .ollama:
            return [] // Models are fetched dynamically from Ollama server
        case .ollamaCloud:
            // Curated fallback list of Ollama Cloud models. Refreshed at runtime
            // via `AIService.fetchOllamaCloudModels()` once an API key is added.
            // Matches the live catalog as of 2026-08-27. Ollama tags several
            // builds ("nemotron-3-nano:30b"), and the bare name 404s, so ids
            // here are copied verbatim from `GET /v1/models`.
            return [
                "gemma4:31b",
                "gpt-oss:120b",
                "gpt-oss:20b",
                "nemotron-3-nano:30b",
                "nemotron-3-super",
                "nemotron-3-ultra",
                "minimax-m3",
                "minimax-m2.7",
                "glm-5.3-flash",
                "glm-5.2",
                "glm-5.1",
                "kimi-k3",
                "kimi-k2.7-code",
                "kimi-k2.6",
                "deepseek-v4-flash:0731",
                "deepseek-v4-pro:0813",
                "qwen3.5:397b",
                "mistral-large-3:675b"
            ]
        case .customOpenAI:
            return [] // Model is configured by user
        case .local:
            // On-device models; AIService picks the runtime by id (see
            // `localRuntime(forModelID:)`):
            //   gemma-4-*   -> LiteRT (Metal GPU, foreground-only)
            //   *-coreml    -> CoreML (Apple Neural Engine, works backgrounded)
            //   *-mlx       -> MLX    (Metal GPU, foreground-only)
            return ["gemma-4-E2B", "gemma-4-E4B",
                    "qwen3.5-2b-coreml", "qwen3.5-0.8b-coreml",
                    "qwen3.5-4b-mlx", "qwen3.5-2b-mlx", "qwen3.5-0.8b-mlx", "phi-4-mini-mlx",
                    "llama-3.2-1b-mlx", "llama-3.2-3b-mlx", "ministral-3b-mlx", "falcon3-3b-mlx", "granite-3.3-2b-mlx"]
        }
    }
}

// MARK: - On-device runtime classification

public extension AIProvider {
    /// The on-device runtime backing a `.local` model id.
    enum LocalRuntime: Sendable {
        /// LiteRT-LM (Gemma) - runs on the Metal GPU.
        case liteRT
        /// MLX - runs on the Metal GPU.
        case mlx
        /// CoreML-LLM - runs on the Apple Neural Engine (ANE).
        case coreML

        /// Whether the runtime executes on the ANE rather than the Metal GPU.
        /// GPU runtimes cannot run while the app is backgrounded (iOS blocks GPU
        /// command-buffer submission), so only ANE runtimes work from the keyboard.
        public var runsOnNeuralEngine: Bool { self == .coreML }
    }

    /// Classifies a `.local` model id by its backing runtime. The id suffix is the
    /// discriminator (`-coreml`, `-mlx`); Gemma ids (`gemma-4-*`) default to LiteRT.
    static func localRuntime(forModelID id: String) -> LocalRuntime {
        if id.hasSuffix("-coreml") { return .coreML }
        if id.hasSuffix("-mlx") { return .mlx }
        return .liteRT
    }

    /// True when a `.local` model runs on the ANE and therefore works while the
    /// app is backgrounded (e.g. driven from the keyboard).
    static func localModelRunsOnNeuralEngine(_ id: String) -> Bool {
        localRuntime(forModelID: id).runsOnNeuralEngine
    }
}

// MARK: - Ollama Cloud free / subscription tiers

public extension AIProvider {
    /// Ollama Cloud models usable with a free API key (no paid subscription).
    ///
    /// Verified against the live Ollama Cloud API on 2026-06-19: each model was
    /// sent a minimal chat request and returned HTTP 200. The split tracks
    /// roughly with model size/recency - open-weight community models are free
    /// while the newest flagship models require a subscription.
    /// See https://ollama.com/upgrade.
    static let ollamaCloudFreeModels: [String] = [
        "gpt-oss:20b",
        "gpt-oss:120b",
        "gemma3:4b",
        "gemma3:12b",
        "gemma3:27b",
        "gemma4:31b",
        "qwen3-coder-next",
        "qwen3-coder:480b",
        "nemotron-3-nano:30b",
        "nemotron-3-super",
        "nemotron-3-ultra",
        "ministral-3:3b",
        "ministral-3:8b",
        "ministral-3:14b",
        "devstral-small-2:24b",
        "devstral-2:123b",
        "minimax-m2.1",
        "minimax-m2.5",
        "minimax-m3",
        "glm-4.7",
        "rnj-1:8b"
    ]

    /// Ollama Cloud models that require a paid subscription. Selecting one
    /// without a plan returns HTTP 403 "this model requires a subscription,
    /// upgrade for access" (verified 2026-06-19). See https://ollama.com/upgrade.
    /// Verified against a free key 2026-08-27. `minimax-m3` and
    /// `nemotron-3-ultra` are deliberately absent: both answer on the free tier
    /// despite their size.
    static let ollamaCloudSubscriptionModels: [String] = [
        "deepseek-v3.1:671b",
        "deepseek-v3.2",
        "deepseek-v4-flash",
        "deepseek-v4-flash:0731",
        "deepseek-v4-pro",
        "deepseek-v4-pro:0813",
        "kimi-k2.5",
        "kimi-k2.6",
        "kimi-k2.7-code",
        "kimi-k3",
        "glm-5",
        "glm-5.1",
        "glm-5.2",
        "qwen3.5:397b",
        "mistral-large-3:675b",
        "minimax-m2.7",
        "gemini-3-flash-preview"
    ]

    /// Whether the given Ollama Cloud model name is usable on the free tier.
    ///
    /// Unknown / newly-added model names are treated as free (optimistic): the
    /// app surfaces the real "requires a subscription" error at request time, so
    /// a stale classification never blocks a genuinely-free model.
    static func isOllamaCloudModelFree(_ model: String) -> Bool {
        !ollamaCloudSubscriptionModels.contains(model)
    }
}

// MARK: - OpenCode Zen free / paid tiers

public extension AIProvider {
    /// OpenCode Zen models usable with the API key alone, at no cost (no payment
    /// method required).
    ///
    /// Empty since 2026-10-18: Zen closed its free tier to third-party apps.
    /// Probed live that day, `big-pickle` and `nemotron-3-ultra-free` answer
    /// 403 FreeTierError ("OpenCode's free tier can only be used from within
    /// OpenCode"), `deepseek-v4-flash-free` and `north-mini-code-free` 400
    /// "Model is unavailable", and `mimo-v2.5-free` 410. The live catalog still
    /// lists `-free` ids, so `isOpencodeZenCatalogModelUsable` drops them from
    /// the fetched list. Re-add a model here only after a live 200 from a key
    /// without a payment method.
    static let opencodeZenFreeModels: [String] = []

    /// OpenCode Zen models that bill pay-as-you-go and require a workspace with a
    /// payment method. Selecting one without billing set up returns
    /// "No payment method. Add a payment method here ..." (verified 2026-06-19).
    /// Token pricing passes through the provider's list price with zero markup.
    ///
    /// Catalog last refreshed 2026-10-17 (added `deepseek-v4.1-flash` and
    /// `qwen3.8-flash`, both measured live that day). The published catalog also lists more GPT/Claude/Qwen
    /// variants (e.g. `gpt-5.5-pro`, `claude-opus-4.6`, `qwen3.7-max`); those are
    /// intentionally not exposed here - keep this list curated, and live-verify
    /// (200 vs 403) any new addition before shipping it.
    static let opencodeZenPaidModels: [String] = [
        "claude-fable-5",
        "claude-opus-4-8",
        "claude-opus-4-7",
        "claude-sonnet-4-6",
        "claude-sonnet-4-5",
        "claude-haiku-4-5",
        "gpt-5.5",
        "gpt-5.4",
        "gpt-5.4-mini",
        "gpt-5.1",
        "gpt-5-nano",
        "gemini-3.1-pro",
        "gemini-3.5-flash",
        "gemini-3-flash",
        "deepseek-v4.1-flash",
        "deepseek-v4-pro",
        "deepseek-v4-flash",
        "glm-5.2",
        "glm-5.1",
        "glm-5",
        "kimi-k2.6",
        "kimi-k2.5",
        "minimax-m2.7",
        "minimax-m2.5",
        "qwen3.8-flash",
        "qwen3.6-plus",
        "qwen3.5-plus",
        "grok-build-0.1"
    ]

    /// Whether the given OpenCode Zen model is usable for free with the API key.
    ///
    /// Uses an explicit allowlist (unlike Ollama Cloud's deny-list): Zen's free
    /// set is a small, fixed promotion while the paid catalog is large and
    /// growing, so anything not explicitly free is treated as pay-as-you-go.
    static func isOpencodeZenModelFree(_ model: String) -> Bool {
        opencodeZenFreeModels.contains(model)
    }

    static let opencodeZenUnavailableModelMessage = "OpenCode Zen’s free models are no longer available in third-party apps. Choose another provider or explicitly select a paid Zen model. No paid model was selected automatically."

    /// Whether a model id from Zen's live `/models` listing can be offered.
    /// The listing still carries the OpenCode-only free models (`-free`
    /// suffix, plus `big-pickle`), which reject third-party apps with 403.
    /// The free allowlist still wins, so a model re-added there shows up.
    static func isOpencodeZenCatalogModelUsable(_ model: String) -> Bool {
        isOpencodeZenModelFree(model) || (!model.hasSuffix("-free") && model != "big-pickle")
    }
}

// MARK: - OpenCode Go (subscription) models

public extension AIProvider {
    /// Models included with the $10/month OpenCode Go subscription. Go shares the
    /// single OpenCode auth key with Zen but routes to its own `/zen/go/v1/`
    /// endpoint; every model is covered by the subscription, so there is no
    /// free/paid split. This is the full published catalog
    /// (https://opencode.ai/docs/go), used only as a fallback - the live list is
    /// fetched from `/zen/go/v1/models` at runtime.
    ///
    /// PROVISIONAL IDs (display names mapped to slugs); the runtime fetch returns
    /// the canonical ids, so this fallback may lag the live catalog slightly.
    static let opencodeGoModels: [String] = [
        "glm-5.3", "glm-5.2", "glm-5.1",
        "kimi-k3", "kimi-k2.7-code", "kimi-k2.6",
        "mimo-v2.6-flash", "mimo-v2.5", "mimo-v2.5-pro",
        "minimax-m3", "minimax-m2.7",
        "qwen3.8-flash", "qwen3.8-max", "qwen3.7-max", "qwen3.7-plus", "qwen3.6-plus",
        "deepseek-v4-pro", "deepseek-v4-flash",
        "longcat-2.0", "hy3"
    ]
}
