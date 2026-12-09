
//  TranscriptionManager.swift
//  VivaDicta
//
//  Created by Anton Novoselov on 2025.09.17
//

import Foundation
import TextProcessing
import AppGroup
import CloudTranscription
import LocalTranscription
import SwiftUI
import TranscriptionCore
import TranscriptionKit
import OAuth
import os
import AICore

/// Central manager coordinating all transcription services in VivaDicta.
///
/// Routes audio-to-text requests through `TranscriptionKit.TranscriptionEngine`,
/// which dispatches to the right cloud or on-device backend based on the
/// `TranscriptionProvider` value the manager constructs from the current
/// `VivaMode` + user settings. After transcription, applies the app's
/// post-processing pipeline (output filter, text formatter, replacements,
/// trailing-period strip).
///
/// ## Thread Safety
///
/// `@MainActor`-isolated for explicit serialization. The engine's cached
/// local services (WhisperKit, Parakeet) hold mutable state that's safe
/// only because the manager serializes access.
@MainActor
@Observable
class TranscriptionManager: Transcriber {
    private let logger = Logger(category: .transcriptionManager)

    private let engine: any TranscriptionEngine
    private let customTranscriptionSource: any CustomTranscriptionModelSource
    private let oauthManager: any OAuthManager

    init(
        engine: any TranscriptionEngine = DefaultTranscriptionEngine(),
        customTranscriptionSource: any CustomTranscriptionModelSource = CustomTranscriptionModelManager.shared,
        oauthManager: any OAuthManager = DefaultOAuthManager.shared
    ) {
        self.engine = engine
        self.customTranscriptionSource = customTranscriptionSource
        self.oauthManager = oauthManager
    }

    /// The currently active transcription mode determining which model to use.
    private(set) var currentMode: VivaMode = .defaultMode

    /// Callback invoked when cloud models are updated (e.g., API key changes).
    public var onCloudModelsUpdate: (() -> Void)?

    /// All available transcription models across all providers.
    var allAvailableModels: [any TranscriptionModel] =
            TranscriptionModelProvider.allParakeetModels +
            TranscriptionModelProvider.allWhisperKitModels +
            TranscriptionModelProvider.allCloudModels

    /// Indicates whether at least one transcription model is available for use.
    var hasAvailableTranscriptionModels: Bool {
        let hasParakeetModels = !TranscriptionModelProvider.allParakeetModels.filter { $0.isDownloaded }.isEmpty
        let hasWhisperKitModels = !TranscriptionModelProvider.allWhisperKitModels.filter { $0.isDownloaded }.isEmpty
        let hasConfiguredCloudModels = TranscriptionModelProvider.allCloudModels.contains { model in
            isConfigured(model)
        }
        let hasCustomModel = customTranscriptionSource.isConfigured
        return hasParakeetModels || hasWhisperKitModels || hasConfiguredCloudModels || hasCustomModel
    }

    var selectedLanguage: String {
        get {
            UserDefaultsStorage.shared.string(forKey: AppGroupCoordinator.kSelectedLanguageKey) ?? "auto"
        }
        set {
            UserDefaultsStorage.shared.set(newValue, forKey: AppGroupCoordinator.kSelectedLanguageKey)
        }
    }

    /// Target language for inline translation during transcription (Soniox).
    /// Empty string means no translation.
    var translationTargetLanguage: String {
        get {
            UserDefaultsStorage.shared.string(forKey: AppGroupCoordinator.kTranslationTargetLanguageKey) ?? ""
        }
        set {
            UserDefaultsStorage.shared.set(newValue, forKey: AppGroupCoordinator.kTranslationTargetLanguageKey)
        }
    }

    /// Sets the current transcription mode and applies its language setting.
    public func setCurrentMode(_ mode: VivaMode) {
        currentMode = mode
        applyModeLanguage(mode)
    }

    private func updateLanguage(_ language: String) {
        selectedLanguage = language
    }

    private func applyModeLanguage(_ mode: VivaMode) {
        let language = mode.transcriptionLanguage ?? "auto"
        updateLanguage(language)
        translationTargetLanguage = mode.translationTargetLanguage ?? ""
    }

    /// Refreshes the list of available cloud models and notifies observers.
    public func updateCloudModels() {
        allAvailableModels =
            TranscriptionModelProvider.allParakeetModels +
            TranscriptionModelProvider.allWhisperKitModels +
            TranscriptionModelProvider.allCloudModels
        onCloudModelsUpdate?()
    }

    /// Returns the transcription model for the current mode if it's available and usable.
    public func getCurrentTranscriptionModel() -> (any TranscriptionModel)? {
        let provider = currentMode.transcriptionProvider
        let modelName = TranscriptionModelProvider.normalizedCloudModelName(currentMode.transcriptionModel)

        if provider == .customTranscription && modelName == "custom" {
            return customTranscriptionSource.configuredModel
        }

        let allModels: [any TranscriptionModel] =
        TranscriptionModelProvider.allParakeetModels +
        TranscriptionModelProvider.allWhisperKitModels +
        TranscriptionModelProvider.allCloudModels

        guard let model = allModels.first(where: { $0.provider == provider && $0.name == modelName }) else {
            return nil
        }

        if let parakeetModel = model as? ParakeetModel {
            return parakeetModel.isDownloaded ? parakeetModel : nil
        } else if let whisperKitModel = model as? WhisperKitModel {
            return whisperKitModel.isDownloaded ? whisperKitModel : nil
        } else if let cloudModel = model as? CloudModel {
            return isConfigured(cloudModel) ? cloudModel : nil
        }

        return model
    }

    /// Transcribes audio using the current mode's model via `TranscriptionEngine`,
    /// then applies the app's post-processing pipeline (filter, text formatter,
    /// replacements, trailing-period strip).
    public func transcribe(
        audioURL: URL,
        progressHandler: TranscriptionProgressHandler? = nil
    ) async throws -> String {
        try await transcribe(audioURL: audioURL, languageOverride: nil, progressHandler: progressHandler)
    }

    /// Same as ``transcribe(audioURL:progressHandler:)``, but `languageOverride`
    /// replaces the mode's language for this one call (the Share/Action
    /// Extension picker). Nothing is written back to the shared language key,
    /// so the next dictation uses the mode's own language again.
    public func transcribe(
        audioURL: URL,
        languageOverride: String?,
        progressHandler: TranscriptionProgressHandler? = nil
    ) async throws -> String {
        guard let model = getCurrentTranscriptionModel() else {
            throw TranscriptionError.transcriptionFailed
        }

        // Before building the request: a vendor's size cap otherwise surfaces as
        // a raw HTTP 400 that names neither the cause nor a way forward.
        try CloudTranscriptionLimits.check(
            audioURL: audioURL,
            providerDisplayName: model.provider.displayName
        )

        let provider = try await makeProvider(for: model, languageOverride: languageOverride)
        let transcriptionResult = try await engine.transcribe(
            audioURL: audioURL,
            using: provider,
            progress: progressHandler
        )

        return postProcess(
            transcriptionResult,
            transcriptionLanguage: languageOverride ?? currentMode.transcriptionLanguage
        )
    }

    /// Runs the same post-processing the file-based path applies, for text that
    /// arrived over the realtime WebSocket instead of an upload. Keeping this
    /// one implementation is the point - filters, formatting, and replacements
    /// must not diverge between the two paths.
    public func postProcessStreamedText(_ text: String) -> String {
        guard getCurrentTranscriptionModel() != nil else { return text }
        return postProcess(
            .plain(text),
            transcriptionLanguage: currentMode.transcriptionLanguage
        )
    }

    private func postProcess(
        _ transcriptionResult: TranscriptionServiceResult,
        transcriptionLanguage: String?
    ) -> String {
        // When inline translation is active (e.g. Soniox Spanish → Russian) the
        // output text is in the TARGET language, so the filler set must match the
        // target, not the source transcription language - otherwise target-language
        // fillers (e.g. Russian "э-э") survive.
        var result = TranscriptionOutputFilter.filter(
            transcriptionResult.text,
            language: Self.outputLanguage(
                transcriptionLanguage: transcriptionLanguage,
                translationTargetLanguage: currentMode.translationTargetLanguage
            ),
            removeFillers: UserDefaults.standard.object(forKey: UserDefaultsStorage.Keys.isFillerRemovalEnabled) as? Bool ?? true
        )

        if currentMode.isAutoTextFormattingEnabled && transcriptionResult.isSpeakerAttributed == false {
            result = TextFormatter.format(result)
        }

        if UserDefaults.standard.object(forKey: UserDefaultsStorage.Keys.isReplacementsEnabled) as? Bool ?? true {
            result = ReplacementsService.applyReplacements(to: result)
        }

        if UserDefaults.standard.object(forKey: UserDefaultsStorage.Keys.isStripTrailingPeriodEnabled) as? Bool ?? false {
            result = TranscriptionOutputFilter.stripTrailingPeriods(result)
        }

        return result
    }

    /// Resolves the language of the transcription *output* for post-processing.
    ///
    /// When inline translation is active the output is in the translation target
    /// language; otherwise it's the source transcription language. Returns the
    /// target language whenever it's set (non-nil and non-empty), falling back to
    /// the source language.
    static func outputLanguage(
        transcriptionLanguage: String?,
        translationTargetLanguage: String?
    ) -> String? {
        if let target = translationTargetLanguage, !target.isEmpty {
            return target
        }
        return transcriptionLanguage
    }

    /// Preloads the WhisperKit model if the current mode uses it. Best-effort
    /// background load that makes the first real transcription faster.
    public func preloadWhisperKitModelIfNeeded() async {
        guard currentMode.transcriptionProvider == .whisperKit else {
            logger.logInfo("📱 Preload skipped: Current mode doesn't use WhisperKit (uses \(self.currentMode.transcriptionProvider.rawValue))")
            return
        }

        guard let model = getCurrentTranscriptionModel(),
              let whisperKitModel = model as? WhisperKitModel else {
            logger.logInfo("📱 Preload skipped: No valid WhisperKit model in current mode")
            return
        }

        logger.logInfo("📱 Starting WhisperKit model preload for: \(whisperKitModel.whisperKitModelName)")
        await engine.preloadWhisperKitModel(named: whisperKitModel.whisperKitModelName)
    }

    // MARK: - Provider Construction

    /// Builds the `TranscriptionProvider` value for the given model. The
    /// manager owns the UserDefaults + AppGroupCoordinator reads so the
    /// engine and the underlying services stay agnostic of user-facing
    /// toggles.
    private func makeProvider(
        for model: any TranscriptionModel,
        languageOverride: String? = nil
    ) async throws -> TranscriptionProvider {
        let selectedLanguage = languageOverride
            ?? UserDefaultsStorage.shared.string(forKey: AppGroupCoordinator.kSelectedLanguageKey)
            ?? "auto"
        let isVADEnabled = UserDefaultsStorage.shared.object(forKey: AppGroupCoordinator.kIsVADEnabled) as? Bool ?? true
        let diarizationEnabled = currentMode.speakerLabelsEnabled
        let translationTarget = UserDefaultsStorage.shared.string(forKey: AppGroupCoordinator.kTranslationTargetLanguageKey) ?? ""

        switch model.provider {
        case .parakeet:
            guard let parakeetModel = model as? ParakeetModel else {
                throw TranscriptionError.unsupportedModel
            }
            return .parakeet(
                modelName: parakeetModel.name,
                displayName: parakeetModel.displayName,
                version: parakeetModel.version,
                options: .init(isVADEnabled: isVADEnabled, vocabulary: parakeetVocabularyIfEnabled())
            )

        case .whisperKit:
            guard let whisperKitModel = model as? WhisperKitModel else {
                throw TranscriptionError.unsupportedModel
            }
            return .whisperKit(
                modelName: whisperKitModel.whisperKitModelName,
                displayName: whisperKitModel.displayName,
                options: .init(
                    language: selectedLanguage,
                    isVADEnabled: isVADEnabled,
                    isSpeakerDiarizationEnabled: diarizationEnabled
                )
            )

        case .openAI:
            return .openAI(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .groq:
            return .groq(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(maxTerms: 25)
            ))

        case .elevenLabs:
            return .elevenLabs(.init(
                apiKey: try requireAPIKey(model),
                modelName: TranscriptionModelProvider.asyncEquivalent(of: model.name),
                language: selectedLanguage,
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .deepgram:
            // Nova 3 used to be two picker rows, the second a `nova-3-multilingual`
            // alias. It was always one model - `nova-3` with `language=multi` -
            // so the rows collapsed into one. Saved settings still carry the old
            // id, so keep resolving it.
            //
            // Auto-detect maps to `multi` rather than being left off: Deepgram
            // defaults an absent language to English, and silently transcribing
            // a Spanish recording as English is a worse default than the price
            // step up to code-switching.
            let modelName = model.name == "nova-3-multilingual" ? "nova-3" : model.name
            let language: String
            if modelName == "nova-3", selectedLanguage == "auto" || selectedLanguage.isEmpty {
                language = "multi"
            } else {
                language = selectedLanguage
            }
            return .deepgram(.init(
                apiKey: try requireAPIKey(model),
                modelName: modelName,
                language: language,
                vocabulary: CustomVocabulary.getTerms(maxTerms: 100),
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .gemini:
            // Language, vocabulary and diarization only reach the dedicated
            // transcription models - the general-purpose Gemini models are
            // prompted instead, and their request shape has nowhere to put them.
            // The thinking level and prompt go the other way: only the prompted
            // models accept them, and `gemini-3.5-transcribe` rejects both.
            let coordinator = AppGroupCoordinator.shared
            return .gemini(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(maxTerms: 1000),
                isSpeakerDiarizationEnabled: diarizationEnabled,
                thinkingLevel: GeminiTranscriptionService.ThinkingLevel(
                    rawValue: coordinator.geminiTranscriptionThinkingLevel
                ) ?? .low,
                prompt: coordinator.geminiTranscriptionPrompt
            ))

        case .mistral:
            return .mistral(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .soniox:
            // This provider is the upload-and-poll `/v1/transcriptions` job,
            // which only accepts `stt-async-*` models. When the realtime model
            // is selected we still land here for the keyboard path and for the
            // fallback after a dropped socket, so swap in the async model -
            // otherwise the very fallback the streaming design relies on would
            // be rejected for sending a realtime slug to the async endpoint.
            return .soniox(.init(
                apiKey: try requireAPIKey(model),
                modelName: TranscriptionModelProvider.asyncEquivalent(of: model.name),
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(),
                isSpeakerDiarizationEnabled: diarizationEnabled,
                translationTargetLanguage: translationTarget
            ))

        case .gladia:
            return .gladia(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(),
                isSpeakerDiarizationEnabled: diarizationEnabled,
                translationTargetLanguage: translationTarget
            ))

        case .speechmatics:
            return .speechmatics(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(),
                isSpeakerDiarizationEnabled: diarizationEnabled,
                translationTargetLanguage: translationTarget
            ))

        case .assemblyAI:
            // AssemblyAI keyterms_prompt allows up to 200 terms on Universal-2
            // (the lower of the two limits, and the language fallback model).
            return .assemblyAI(.init(
                apiKey: try requireAPIKey(model),
                modelName: model.name,
                language: selectedLanguage,
                vocabulary: CustomVocabulary.getTerms(maxTerms: 200),
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .cohere:
            let language = normalizedLanguage(
                for: selectedLanguage,
                supportedCodes: Set(TranscriptionModelProvider.cohereLanguages.keys),
                fallback: "en"
            )
            return .cohere(.init(apiKey: try requireAPIKey(model), modelName: model.name, language: language))

        case .cartesia:
            let language = normalizedLanguage(
                for: selectedLanguage,
                supportedCodes: Set(TranscriptionModelProvider.cartesiaLanguages.keys),
                fallback: "en"
            )
            return .cartesia(.init(apiKey: try requireAPIKey(model), modelName: model.name, language: language))

        case .xai:
            // xAI STT rejects `format=true` without a language, so fall back to
            // "en" whenever the globally selected language is "auto".
            // nil on auto-detect: forcing "en" transcribed every non-English
            // dictation as English. See XaiTranscriptionService.Config.language.
            let language = selectedLanguage == "auto" || selectedLanguage.isEmpty
                ? nil
                : normalizedLanguage(
                    for: selectedLanguage,
                    supportedCodes: Set(TranscriptionModelProvider.xaiLanguages.keys),
                    fallback: "en"
                )
            // Either credential alone is enough: the subscription token is a
            // drop-in bearer for the console key, and the service falls back to
            // the key when xAI turns the subscription down.
            let apiKey = (model as? CloudModel)?.apiKey ?? ""
            let subscriptionToken = await grokSubscriptionToken()
            guard subscriptionToken != nil || !apiKey.isEmpty else {
                throw CloudTranscriptionError.missingAPIKey
            }
            return .xai(.init(
                apiKey: apiKey,
                subscriptionToken: subscriptionToken,
                language: language,
                isSpeakerDiarizationEnabled: diarizationEnabled
            ))

        case .customTranscription:
            guard let customModel = model as? CustomTranscriptionModel else {
                throw CloudTranscriptionError.unsupportedProvider
            }
            return .custom(.init(
                apiEndpoint: customModel.apiEndpoint,
                apiKey: customModel.apiKey,
                modelName: customModel.modelName,
                language: selectedLanguage,
                requestFormat: customModel.requestFormat
            ))
        }
    }

    /// Whether the model has a usable credential right now - its provider's API
    /// key, or a Grok subscription for the providers that accept one.
    private func isConfigured(_ model: CloudModel) -> Bool {
        model.apiKey != nil || (model.provider.acceptsGrokSubscription && isGrokSignedIn)
    }

    private var isGrokSignedIn: Bool {
        oauthManager.isSignedIn(provider: GrokOAuthProvider())
    }

    /// The Grok subscription access token, or nil when the user has not signed
    /// in or the stored credential can no longer be refreshed. A refresh
    /// failure is not fatal here - the API key path is still open.
    private func grokSubscriptionToken() async -> String? {
        guard isGrokSignedIn else { return nil }
        do {
            return try await oauthManager.validAccessToken(for: GrokOAuthProvider()).token
        } catch {
            logger.logWarning("Grok OAuth token unavailable for transcription: \(error.localizedDescription)")
            return nil
        }
    }

    private func requireAPIKey(_ model: any TranscriptionModel) throws -> String {
        guard let cloudModel = model as? CloudModel, let apiKey = cloudModel.apiKey, !apiKey.isEmpty else {
            throw CloudTranscriptionError.missingAPIKey
        }
        return apiKey
    }

    private func normalizedLanguage(for picked: String, supportedCodes: Set<String>, fallback: String) -> String {
        if picked == "auto" || picked.isEmpty || !supportedCodes.contains(picked) {
            return fallback
        }
        return picked
    }

    /// Returns the custom vocabulary terms when both spelling corrections and
    /// Parakeet vocabulary boosting are enabled by the user. Empty otherwise.
    private func parakeetVocabularyIfEnabled() -> [String] {
        let spellingEnabled = UserDefaultsStorage.appPrivate.object(
            forKey: UserDefaultsStorage.Keys.isSpellingCorrectionsEnabled
        ) as? Bool ?? true

        let boostingEnabled = UserDefaultsStorage.appPrivate.bool(
            forKey: UserDefaultsStorage.Keys.isParakeetVocabularyBoostingEnabled
        )

        guard spellingEnabled && boostingEnabled else { return [] }
        return CustomVocabulary.getTerms()
    }
}
