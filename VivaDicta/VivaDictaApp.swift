//
//  VivaDictaApp.swift
//  VivaDicta
//
//  Created by Anton Novoselov on 2025.08.02
//

import SwiftUI
import Analytics
import AppGroup
import SwiftData
import os
import AppIntents
import CoreSpotlight
import ActivityKit
import TipKit
import Presets

@main
struct VivaDictaApp: App {
#if !os(macOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
#endif
    
    @State private var dataController: DataController
    @State private var modelContainer: ModelContainer
    @State private var router: Router

    @State var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(UserDefaultsStorage.Keys.hasCompletedOnboarding, store: UserDefaultsStorage.appPrivate)
    private var hasCompletedOnboarding = false

    /// Settings -> Advanced -> Return to App. On by default: for the hosts in
    /// `StateLosingHostApps` the manual return puts the user back where they
    /// were, and the automatic one does not.
    @AppStorage(UserDefaultsStorage.Keys.isSkipStateLosingHostReturnEnabled)
    private var isSkipStateLosingHostReturnEnabled = false
    
    private let logger = Logger(category: .app)

    init() {
        #if DEBUG || QA
        if ProcessInfo.processInfo.arguments.contains("UI-TESTING") {
            UIView.setAnimationsEnabled(false)
            if let bundleId = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleId)
            }
            // Inline the App Group ID so this wipe runs before any
            // AppGroupCoordinator.shared access, which would trigger the
            // singleton's init (registering observers, etc.) before state
            // is cleared.
            let appGroupId = "group.com.antonnovoselov.VivaDicta"
            UserDefaults(suiteName: appGroupId)?
                .removePersistentDomain(forName: appGroupId)
        }
        #endif
        
        // Track app launch count for analytics and feature gating
        AppLaunchTracker.recordLaunch()

        // Register UserDefaults defaults for settings that should default to true

        UserDefaultsStorage.shared.register(defaults: [
            AppGroupCoordinator.isHapticsEnabled: true
        ])
        UserDefaults.standard.register(defaults: [
            UserDefaultsStorage.Keys.isICloudSyncEnabled: true
        ])

        // Live Translation now defaults to off for fresh installs. Users who
        // already had the toolbar button (any install that has launched before)
        // keep it, unless they explicitly turned it off in Advanced settings.
        if !AppLaunchTracker.isFirstLaunch,
           UserDefaults.standard.object(forKey: UserDefaultsStorage.Keys.isLiveTranslationEnabled) == nil {
            UserDefaults.standard.set(true, forKey: UserDefaultsStorage.Keys.isLiveTranslationEnabled)
        }

        // Initialize Persistence
        let modelContainer: ModelContainer
        let appGroupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroupCoordinator.shared.appGroupId)!
        let isICloudSyncEnabled = UserDefaults.standard.bool(forKey: UserDefaultsStorage.Keys.isICloudSyncEnabled)

        do {
            let sharedStoreURL = appGroupURL.appendingPathComponent("VivaDicta.sqlite")
            let config = ModelConfiguration(
                url: sharedStoreURL,
                cloudKitDatabase: isICloudSyncEnabled
                    ? .private("iCloud.com.antonnovoselov.VivaDicta")
                    : .none
            )
            modelContainer = try ModelContainer(
                for: Transcription.self, VocabularyWord.self, WordReplacement.self, TranscriptionVariation.self, ExtractedReminderDraft.self, ExtractedCalendarEventDraft.self, CustomRewritePreset.self, RewritePreset.self, TranscriptionTag.self, TranscriptionTagAssignment.self, ChatMessage.self, ChatConversation.self, MultiNoteConversation.self, SmartSearchConversation.self,
                configurations: config
            )
        } catch {
            logger.logError("Error loading ModelContainer; switching to in-memory storage. \(error.localizedDescription)")
            let config = ModelConfiguration(isStoredInMemoryOnly: true)
            modelContainer = try! ModelContainer(
                for: Transcription.self, VocabularyWord.self, WordReplacement.self, TranscriptionVariation.self, ExtractedReminderDraft.self, ExtractedCalendarEventDraft.self, CustomRewritePreset.self, RewritePreset.self, TranscriptionTag.self, TranscriptionTagAssignment.self, ChatMessage.self, ChatConversation.self, MultiNoteConversation.self, SmartSearchConversation.self,
                configurations: config
            )
        }
        
        self._modelContainer = .init(initialValue: modelContainer)

        // Set static model container references for services that use SwiftData lookups
        CustomVocabulary.modelContainer = modelContainer
        ReplacementsService.modelContainer = modelContainer

        let dataController = DataController(modelContainer: modelContainer)
        self._dataController = .init(initialValue: dataController)
        
        let router = Router()
        self._router = .init(initialValue: router)
        
        AppDependencyManager.shared.add(dependency: dataController)
        AppDependencyManager.shared.add(dependency: router)
        
        self._appState = State(initialValue: AppState(modelContainer: modelContainer))
        
        // Initialize app directories
        FileManager.createAppDirectories()
        
        // Check if user tapped "Open Settings" in onboarding before app was terminated
        // This handles the case where app terminates when enabling Full Access
        if UserDefaultsStorage.appPrivate.bool(forKey: UserDefaultsStorage.Keys.didTapOpenSettingsInOnboarding) {
            UserDefaultsStorage.appPrivate.set(true, forKey: UserDefaultsStorage.Keys.hasCompletedOnboarding)
            // Stamp latest release ID so What's New doesn't show for fresh installs
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            if let release = WhatsNewCatalog.release(for: currentVersion) {
                UserDefaultsStorage.appPrivate.set(release.id, forKey: UserDefaultsStorage.Keys.lastSeenWhatsNewVersion)
            }
            UserDefaultsStorage.appPrivate.removeObject(forKey: UserDefaultsStorage.Keys.didTapOpenSettingsInOnboarding)
        }
        
        // Clean up any stuck Live Activities from previous session on cold start
        Task {
            let activityCount = Activity<VivaDictaLiveActivityAttributes>.activities.count
            for activity in Activity<VivaDictaLiveActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            if activityCount > 0 {
                let cleanupLogger = Logger(category: .app)
                cleanupLogger.logInfo("🧹 Cleaned up \(activityCount) stuck Live Activities on cold start")
            }
        }
        
        // Reset session state on app launch to prevent stale state issues
        AppGroupCoordinator.shared.resetSessionStateOnAppLaunch()
        
        ShortcutsProvider.updateAppShortcutParameters()

        // TODO: - It's not working, keeping for reference. It was presumed to work with ToggleKeyboardFlowIntent.
        // Set up handler for keyboard session activation from intent
        AppGroupCoordinator.shared.onKeyboardSessionActivated = {
            let logger = Logger(category: .app)
            logger.logInfo("🎙️ Keyboard session activated - starting prewarm")
            
            // Start audio prewarm session when keyboard session is activated
            Task {
                do {
                    try await AudioPrewarmManager.shared.startPrewarmSession()
                    logger.logInfo("🎙️ Hot Mic activated from keyboard session")
                } catch {
                    logger.logError("⚠️ Failed to start prewarm session: \(error.localizedDescription)")
                }
            }
        }
        
    }
    
    var body: some Scene {
        WindowGroup {
            if hasCompletedOnboarding {
                MainView()
                    .task {
                        try? Tips.configure([
                            .datastoreLocation(.applicationDefault)])
                    }
                    .onAppear {
                        NotesSearchToolRuntime.modelContainer = modelContainer

                        // Set the AppState reference for quick actions
#if !os(macOS)
                        SceneDelegate.appState = appState
                        PendingAppIntentAction.shared.drain()
#endif

                        if SmartSearchFeature.isEnabled {
                            // Index all transcriptions for RAG Smart Search
                            Task {
                                await RAGIndexingService.shared.indexAllIfNeeded(modelContext: modelContainer.mainContext)
                            }
                        }

                        // Set up handler for session termination from Live Activity
                        AppGroupCoordinator.shared.onTerminateSessionFromLiveActivity = {
                            logger.logInfo("🔴 Session termination requested from Live Activity")

                            // End audio prewarm session
                            AudioPrewarmManager.shared.endSession()

                            // End Live Activity
                            Task {
                                await appState.endLiveActivity()
                            }
                            
                            logger.logInfo("🔴 Terminated audio session and Live Activity")
                        }
                        
                        // Set up handler for keyboard session expiration (timeout)
                        AppGroupCoordinator.shared.onKeyboardSessionExpired = {
                            logger.logInfo("⏰ Keyboard session expired - cleaning up Live Activity")

                            // End Live Activity when session times out
                            Task {
                                await appState.endLiveActivity()
                            }
                        }

                        // Set up handler for recording state changes
                        AppGroupCoordinator.shared.onRecordingStateChanged = { isRecording in
                            Task {
                                if isRecording {
                                    await appState.updateLiveActivityState(.recording)
                                } else {
                                    await appState.updateLiveActivityState(.idle)
                                }
                            }
                        }

                        // Set up handler for transcription processing
                        AppGroupCoordinator.shared.onTranscriptionTranscribing = {
                            Task {
                                await appState.updateLiveActivityState(.transcribing)
                            }
                        }

                        // Set up handler for AI processing
                        AppGroupCoordinator.shared.onTranscriptionEnhancing = {
                            Task {
                                await appState.updateLiveActivityState(.enhancing)
                            }
                        }

                        // Set up handler for transcription completion - return to idle.
                        // Observe-only: the keyboard extension consumes the text.
                        AppGroupCoordinator.shared.onTranscriptionCompletionObserved = {
                            Task {
                                await appState.updateLiveActivityState(.idle)
                            }
                        }

                        // Set up handler for transcription error - return to idle
                        AppGroupCoordinator.shared.onTranscriptionError = {
                            Task {
                                await appState.updateLiveActivityState(.idle)
                            }
                        }
                    }
                    .environment(appState)
                    .environment(router)
                    .onOpenURL { url in
                        handleDeepLink(url)
                    }
                    .onContinueUserActivity("com.antonnovoselov.VivaDicta.viewTranscription") { userActivity in
                        try? handleTranscriptionActivity(userActivity)
                    }
                    .onChange(of: scenePhase) { oldPhase, newPhase in
                        if oldPhase == .active && newPhase == .inactive {
                            appState.showKeyboardReturnPrompt = false
                        }
                        
                        switch newPhase {
                        case .active:
                            logger.logInfo("🎬 App became active - checking for stale Live Activity")
                            appState.checkAndEndStaleLiveActivity()
                            RecentNotesCache.syncFromDatabase(modelContext: modelContainer.mainContext)
                            WebhookDeliveryService.shared.activate()
                        case .inactive:
                            logger.logInfo("🎬 App became inactive")
                        case .background:
                            logger.logInfo("🎬 App went to background")
                            // Free on-device LLMs when backgrounding normally - but
                            // NOT during a keyboard session, where the keyboard
                            // relies on the model staying loaded to serve requests
                            // from the background (CoreML/ANE).
                            if !AppGroupCoordinator.shared.isKeyboardSessionActive {
                                Task { await OnDeviceModelMemory.shared.unloadAll(reason: "app backgrounded") }
                            }
                            updateShortcutItems()
                            RecentNotesCache.syncFromDatabase(modelContext: modelContainer.mainContext)
                        @unknown default:
                            break
                        }
                    }
            } else {
                OnboardingView {
                    HapticManager.celebration()
                    hasCompletedOnboarding = true
                    // Discard any App Intent action that arrived during onboarding -
                    // the user never saw the main UI, so firing it once MainView
                    // appears would be surprising. See PendingAppIntentAction.
#if !os(macOS)
                    PendingAppIntentAction.shared.clear()
#endif
                    // Stamp latest release ID so What's New doesn't show for fresh installs
                    let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
                    if let release = WhatsNewCatalog.release(for: currentVersion) {
                        UserDefaultsStorage.appPrivate.set(release.id, forKey: UserDefaultsStorage.Keys.lastSeenWhatsNewVersion)
                    }
                }
            }
        }
        .modelContainer(modelContainer)
    }
    
    
    private func attemptReturnToHost(hostId: String) {
        // Keyboard session flow:
        // 1. If we CAN return to host app: Start recording → Return to host
        //    User sees recording already happening when they arrive
        // 2. If we CANNOT return: Start recording → Show return prompt → User manually switches
        //    User sees recording already happening when they arrive
        
        // `.notice` rather than `.info` throughout this path: info-level
        // entries are memory backed, so they are gone by the time a device log
        // is collected - and the app is usually terminated moments after a
        // handoff, which is exactly when a wrong host needs explaining.
        logger.logNotice("🔄 Attempting to return to host: \(hostId)")

        // Declining a scheme we *do* hold, on purpose - so no unrecognized-host
        // report, and a distinct line in the log to explain the choice.
        if StateLosingHostApps.shouldDeclineReturnURL(
            hostId: hostId,
            isSkipEnabled: isSkipStateLosingHostReturnEnabled
        ) {
            logger.logNotice("🙅 Skipping URL scheme for state-losing host: \(hostId) - it would open a new tab/chat/message, so asking for a manual return instead")
            startRecordingAndShowReturnPrompt()
            return
        }

        if let url = returnURL(forHostId: hostId) {
            logger.logNotice("🚀 Found return URL, attempting to open: \(url.absoluteString)")

            Task {
                // Check if we have a transcription model selected
                guard let vm = appState.recordViewModel else {
                    logger.logError("❌ RecordViewModel not available")
                    appState.showKeyboardReturnPrompt = true
                    return
                }

                if vm.transcriptionManager.getCurrentTranscriptionModel() == nil {
                    logger.logWarning("⚠️ No transcription model selected - showing keyboard return prompt")
                    appState.showKeyboardReturnPrompt = true
                    return
                }

                // Recording starts before the open is known to have succeeded.
                // `open` only reports failure once it has already tried, and the
                // user arrives in the host app expecting to be recording
                // already, so waiting for the answer would cost the head of the
                // recording. A failure falls back to the prompt below.
                logger.logInfo("🎙️ Starting recording before returning to host app")
                vm.startCaptureAudio(sourceTag: SourceTag.keyboard)

                // Small delay to ensure recording is fully started
                try? await Task.sleep(for: .milliseconds(200))

                // Now return to the host app
                if await UIApplication.shared.open(url) {
                    logger.logNotice("✅ Successfully opened host app: \(hostId) with recording started")
                } else {
                    logger.logError("❌ Failed to open host app: \(hostId)")
                    appState.showKeyboardReturnPrompt = true
                }
            }
        } else {
            logger.logNotice("❌ No URL scheme available for host: \(hostId)")
            // No URL scheme found - start recording and show keyboard return prompt
            // so user can switch back manually and find recording already in progress
            startRecordingAndShowReturnPrompt()

            trackUnrecognizedHostIfNeeded(hostId)
        }
    }

    /// The manual-return path: start recording, then ask the user to switch
    /// back themselves, so they arrive to find recording already in progress.
    private func startRecordingAndShowReturnPrompt() {
        Task {
            if let vm = appState.recordViewModel,
               vm.transcriptionManager.getCurrentTranscriptionModel() != nil {
                logger.logInfo("🎙️ Starting recording before showing manual switch sheet")
                vm.startCaptureAudio(sourceTag: SourceTag.keyboard)
            }
            appState.showKeyboardReturnPrompt = true
        }
    }
    
    private func handleDeepLink(_ url: URL) {
        logger.logInfo("📱 Received deep link: \(url.absoluteString)")

        // Handle audio files opened via "Open With" from Files app
        if url.isFileURL {
            handleOpenWithAudioFile(url)
            return
        }

        // Handle universal links from vivadicta.com
        if url.host == "vivadicta.com" || url.host == "www.vivadicta.com" {
            logger.logInfo("🔗 Universal link opened: \(url.absoluteString)")
            logger.logInfo("🔗 Path: \(url.path)")
            // App opened via universal link - currently just opens to main screen
            return
        }

        // Handle deep links from keyboard extension
        if url.absoluteString.starts(with: "vivadicta://record-for-keyboard") {
            logger.logInfo("📱 Recognized as keyboard recording request")

            appState.startLiveActivity()

            // Start audio prewarm session and wait for it to be ready before recording
            Task {
                do {
                    // Start and await prewarm session to ensure it's fully ready
                    try await AudioPrewarmManager.shared.startPrewarmSession()
                    logger.logInfo("🎙️ Prewarm session fully ready")
                    
                    // Extract hostId from URL query parameters
                    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                    let hostId = components?.queryItems?.first(where: { $0.name == "hostId" })?.value

                    // Activate keyboard session to notify keyboard that hot mic is ready
                    let timeoutSeconds = AudioPrewarmManager.shared.audioSessionTimeout
                    AppGroupCoordinator.shared.activateKeyboardSession(
                        timeoutSeconds: timeoutSeconds
                    )
                    
                    logger.logInfo("🎙️ Hot Mic and keyboard session activated from deeplink")
                    
                    // Now that prewarm is ready, attempt to return to host and start recording
                    if let hostId = hostId {
                        attemptReturnToHost(hostId: hostId)
                    } else {
                        // The keyboard couldn't resolve its host app, so there is
                        // nowhere to teleport back to. Start recording and show the
                        // return prompt so the user can switch back by hand.
                        if let vm = appState.recordViewModel,
                           vm.transcriptionManager.getCurrentTranscriptionModel() != nil {
                            logger.logNotice("🎙️ Starting recording before showing manual switch prompt (no hostId)")
                            vm.startCaptureAudio(sourceTag: SourceTag.keyboard)
                        }
                        appState.showKeyboardReturnPrompt = true
                    }
                    
                    
                    
                    
                } catch {
                    logger.logError("⚠️ Failed to start prewarm session: \(error.localizedDescription)")
                    // If prewarm fails, still try to show keyboard return prompt as fallback
                    appState.showKeyboardReturnPrompt = true
                }
            }
        } else if url.absoluteString.starts(with: "vivadicta://activate-for-keyboard") {
            logger.logInfo("📱 Recognized as keyboard session activation request (text processing)")

            Task {
                do {
                    // The prewarm session is REQUIRED here even though this path
                    // never records. The app declares the `audio` background
                    // mode, and an active AVAudioSession with a running engine
                    // is what keeps the main app resident once the keyboard
                    // returns the user to the host app - which is how the
                    // keyboard's text-processing request gets serviced at all.
                    // Dropping this call suspends the app and text actions
                    // silently stop working. It is a background-execution
                    // anchor, not an audio feature.
                    //
                    // needsMicrophone: false - this path processes text and
                    // never reads the mic, so it holds the session without
                    // acquiring a Bluetooth input route. Requesting one would
                    // drop the user's headphones into headset audio for the
                    // whole timeout in exchange for nothing. A recording
                    // arriving later rebuilds the session with the real route.
                    try await AudioPrewarmManager.shared.startPrewarmSession(needsMicrophone: false)
                    logger.logInfo("🎙️ Prewarm session ready for text processing")

                    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
                    let hostId = components?.queryItems?.first(where: { $0.name == "hostId" })?.value

                    let timeoutSeconds = AudioPrewarmManager.shared.audioSessionTimeout
                    AppGroupCoordinator.shared.activateKeyboardSession(
                        timeoutSeconds: timeoutSeconds
                    )

                    logger.logInfo("🎙️ Keyboard session activated for text processing")

                    // Return to host app without starting recording
                    if let hostId = hostId {
                        returnToHost(hostId: hostId)
                    } else {
                        appState.showKeyboardReturnPrompt = true
                    }
                } catch {
                    logger.logError("⚠️ Failed to start prewarm session for text processing: \(error.localizedDescription)")
                    appState.showKeyboardReturnPrompt = true
                }
            }
        } else if url.absoluteString == "startRecordFromWidget" {
            logger.logInfo("📱 Recognized as widget recording request")

            // Start recording
            appState.shouldStartRecording = true
            logger.logInfo("🎙️ Starting recording from widget deeplink")
        } else if url.absoluteString == "openAskFromWidget" {
            logger.logInfo("📱 Recognized as widget Ask AI request")

            appState.shouldShowChats = true
        } else if url.absoluteString == "openSearchFromWidget" {
            logger.logInfo("📱 Recognized as widget Search request")

            appState.shouldFocusSearch = true
        } else if url.absoluteString.starts(with: "vivadicta://transcribe-shared") {
            logger.logInfo("📱 Recognized as share extension transcription request")

            // Handle shared audio from Share Extension
            appState.shouldTranscribeSharedAudio = true
            logger.logInfo("🎵 Will transcribe shared audio file")
        } else {
            logger.logWarning("📱 Unknown deep link URL: \(url.absoluteString)")
        }
    }
    
    
    private func handleOpenWithAudioFile(_ url: URL) {
        logger.logInfo("📂 Received audio file via Open With: \(url.lastPathComponent)")

        guard url.startAccessingSecurityScopedResource() else {
            logger.logError("❌ Failed to access security-scoped resource")
            return
        }

        defer { url.stopAccessingSecurityScopedResource() }

        let audioDirectory = FileManager.appDirectory(for: .audio)
        let fileExtension = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let destinationURL = audioDirectory.appendingPathComponent("\(UUID().uuidString).\(fileExtension)")

        // Read before the copy, which gets a new file creation date.
        let recordingTime = RecordingTime.importing(from: url)

        do {
            try FileManager.default.copyItem(at: url, to: destinationURL)
            logger.logInfo("📂 Copied audio file to: \(destinationURL.lastPathComponent)")
            appState.openedAudioRecordingTime = recordingTime
            appState.openedAudioFileURL = destinationURL
        } catch {
            logger.logError("❌ Failed to copy opened audio file: \(error.localizedDescription)")
        }
    }

    /// Returns to the host app without starting recording.
    /// Used by the text processing keyboard flow.
    private func returnToHost(hostId: String) {
        logger.logNotice("🔄 Returning to host app (no recording): \(hostId)")

        guard let url = returnURL(forHostId: hostId) else {
            logger.logNotice("❌ No return URL for host: \(hostId)")
            trackUnrecognizedHostIfNeeded(hostId)
            appState.showKeyboardReturnPrompt = true
            return
        }

        Task {
            if await UIApplication.shared.open(url) {
                logger.logNotice("✅ Returned to host app: \(hostId)")
            } else {
                logger.logError("❌ Failed to open host app: \(hostId)")
                appState.showKeyboardReturnPrompt = true
            }
        }
    }

    /// Host apps that are known to have no way back, so their bundle IDs are
    /// not worth reporting as unrecognized.
    ///
    /// Two kinds of entry: system services that are not really "apps" the user
    /// came from, and shipping apps already checked by hand and found to
    /// register neither a URL scheme nor a usable universal link.
    private static let knownNoSchemeHosts: Set<String> = [
        "com.apple.SafariViewService",  // SFSafariViewController in-app browser
        "com.apple.springboard",        // iOS home screen
        "com.apple.Spotlight",          // Spotlight search
        "com.apple.journal",            // Apple Journal
        "com.apple.AppleMediaServicesUI.ComposeReviewExtension", // App Store review
        "com.antonnovoselov.VivaDicta", // Own app
        "com.dmitrii.medvedev.gptalk",  // GPChat/Xenova AI - no known URL scheme
        "com.saner.ai",                 // Saner AI - no known URL scheme
        "dk.FirstForm.SnappyNotesiOS",  // Snappy Notes - no known URL scheme
        "com.ai.venice",                // Venice AI - no known URL scheme
        "com.replay.Echo",              // Echo by Replay - no known URL scheme
        "com.avast.ios.security",       // Avast Security - no known URL scheme
        "com.elaborapp.NoteBox",        // NoteBox - no known URL scheme
        "com.ios.aquaMagic062516.cn",   // Unknown app
        "com.lixkit.diary",             // Diary app - no known URL scheme
        "com.weichart.Zettel",          // Zettel Notes - no known URL scheme
        "mystxtalk",                    // Unknown messaging app
        "ru.ozon.sellerApp",            // Ozon Seller - no known URL scheme
        "kz.origon.empapp",             // KZ telemedicine app - no known URL scheme
        "com.cloud-compiler",           // CodeSnack IDE - no known URL scheme
        "com.corp.messenger.syncer",    // Syncer corporate messenger - no known URL scheme
        "com.yottaram.eMoods",          // eMoods tracker - no known URL scheme
        "com.anton",                    // Not a shipping App Store app - a dev build

        // Apple view services and system apps that register no URL types.
        // Read from the shipping binaries in the simulator runtimes.
        "com.apple.campo",              // Campo (Siri chatbot, iOS 27) - no CFBundleURLTypes
        "com.apple.mobilesms.compose",  // MessagesViewService - the compose sheet over other apps
        "com.apple.ShortcutsUI",        // ShortcutsUI view service - no CFBundleURLTypes

        // Checked by hand: no custom scheme, and no universal link that opens
        // the app at its root.
        "com.deepseek.chat",            // DeepSeek - AASA lists the bundle with an empty paths array
        "com.hevyapp.hevy",             // Hevy - AASA has no root path, only per-object routes
        "org.edupage",                  // EduPage - no AASA, no known scheme
        "com.rivetrune.cognilog",       // CogniLog - no AASA, no known scheme
        "com.davetech.todo",            // MinimaList to-do - no AASA, no known scheme
        "cc.calacatta.happiest",        // Not on any App Store storefront; calacatta.cc does not resolve
        "tech.baye.OpenCat",            // OpenCat - no AASA, no documented scheme
        "Mailroom.Canary-iOS",          // Canary Mail - canarymail.io serves no AASA
        "4GU63N96WE.com.p5sys.jumpdesktop", // Jump Desktop - no AASA, no known scheme
        "org.kodiakgaming.Whisper-Secrets", // Whisper Secrets - no AASA
        "ch.migrosbank.iphonebanking",  // Migros Bank - no AASA
        "com.tencent.workbuddy.app",    // Not on any App Store storefront
        "com.whisper.social",           // Whisper Social - no AASA
        "com.yottagames.gameofmafia",   // The Grand Mafia - no AASA
        "cz.mobilcomm.askwatch",        // Ask Watch AI - no AASA
        "ru.kwork.messenger",           // Kwork - no AASA
        "com.t3tools.t3code.swiftui",   // Sibling bundle of com.t3tools.t3code
        "com.apple.siri",               // Siri.app registers no CFBundleURLTypes

        // Telegram forks. They share tg:// with official Telegram, so mapping
        // it would let iOS hand the user to whichever claimant it picks.
        "org.denshe.telegramdev",       // Telegram dev build, not on the App Store
        "com.olcorporation.olai",       // iMe: Telegram AI Messenger

        // Checked 2026-09-28: a personal fork of Happy (slopus/happy). Its
        // app.config.js registers the same happy:// scheme as com.ex3ndr.happy,
        // so mapping it would hand the user to whichever claimant iOS picks.
        "com.omachala.happy",           // Happy fork - shares happy:// with com.ex3ndr.happy

        // Checked 2026-09-27: no custom scheme, and no universal link that
        // opens the app at its root.
        "com.anuvadini.keyboard",       // Desi AI GenZ Keyboard container app - no AASA, no scheme
        "com.booking.pulse",            // Pulse for Booking.com Partners - booking.com AASA lists the consumer app only
        "com.doordash.dasher",          // DoorDash Dasher - doordash.com AASA lists Consumer/Merchant/Caviar only
        "com.larksuite.feishu.ka.fssw", // Feishu KA custom build - not in applink.feishu.cn AASA; lark:// belongs to other bundles
        "com.microsoft.to-do",          // Microsoft To Do - AASA lists Outlook only; ms-to-do:// has no primary source
        "com.supersethealth.superset",  // Bevel (ex Superset) - bevel.health serves no AASA
        "ru.yandex.uber",               // Fasten Russia taxi (ex Uber Russia bundle) - no AASA anywhere
        "ai.qwenlm.chat.ios",           // Qwen Studio - qwen.com AASA lists only com.tongyi.intl
        "com.scaleforce.mobile.myexcitel", // my Excitel - no AASA
        "co.anysphere.sand",            // Grok Bot (X Corp) - x.ai AASA matches only concrete share ids, no catch-all
        "com.apple.Preferences",        // Settings - only App-prefs://, a private scheme Apple rejects in review
        "com.apple.WritingToolsUIService", // Writing Tools view service
        "com.apple.GenerativePlaygroundApp", // Image Playground - no known scheme
        "com.apple.mobilephone",        // Phone - tel: needs a number, nothing opens the app bare
        "com.x.xchat",                  // X Chat - x.com AASA lists it under webcredentials only
        "com.gingerlabs.Notability",    // Notability - AASA covers deep note paths only, no scheme found
        "agata.Snippets",               // QuickPaste - no AASA, no scheme
        "ru.bankffin.ffbank",           // Freedom Finance Bank - off the App Store, no AASA
        "ru.wildberries.wbworkspace",   // WB Chat - AASA covers /join/* invites only
        "kras-abs.ru.MC-VK-Komfort",    // Dom KOMFORT management-company app - no AASA
        "cz.chmu.pocasi",               // CHMI weather - no AASA
        "online.anero.app",             // Anero - no AASA

        // Checked 2026-10-03: no custom scheme found, and no universal link
        // that opens the app at its root.
        "com.satisfyer.connect",        // Satisfyer Connect - satisfyer.com serves no AASA
        "ru.yandex.telemost",           // Yandex Telemost - AASA covers /j/* and /join/* meeting links only
        "com.bitrixsoft.cpmobile",      // Bitrix24 - AASA covers per-portal deep paths only
        "com.grindrguy.grindrx",        // Grindr - AASA covers /blog and /content-hub only
        "com.guion.flicknote",          // FlickNote - flicknote.app serves no AASA
        "com.museai.asst.mobile",       // not on the App Store, nothing to verify
        "life.dailypresence.presence",  // Presence - no seller site, no AASA
        "com.taskrabbit.site",          // Taskrabbit - AASA has no root path; /dashboard would pull the user out of the chat or form they were typing in

        // Checked 2026-10-10: no custom scheme found, and no universal link
        // that opens the app at its root.
        "app.ish.iSH",                  // iSH Shell - app/Info.plist in ish-app/ish registers no URL types; no AASA
        "ai.perplexity.comet.ios",      // Comet browser - perplexity.ai AASA lists the id under webcredentials only
        "com.tinginteractive.usms",     // TextNow - textnow.com AASA has webcredentials only, no applinks
        "a4a.radarlive",                // Adam4Adam - no AASA on any seller domain
        "com.consim.bharatMatrimony",   // Bharat Matrimony - AASA covers /bm.php* and /c/e.php* only
        "com.kunchenguid.sshhip",       // SSHHIP - sshhip.com serves no AASA
        "com.security.BatteryCam",      // Anker eufy - no AASA on eufy.com / eufylife.com
        "com.amazon.echo",              // Amazon Alexa - AASA has no root path; /spa/* is the web-app shell and would navigate away
        "com.zoho.zmail",               // Zoho Mail - AASA matches /zm/* with a #mail* fragment only; an inbox link would pull the user out of the draft
        "com.apple.MailCompositionService", // Mail compose sheet hosted in another app
        "com.apple.DocumentManagerUICore.SaveToFiles", // "Save to Files" sheet
        "com.t3tools.t3code.swiftui.dev.AUW3D5DD4J", // third-party dev build of the T3 Code fork; no verifiable mapping
        "com.superhuman.Superhuman",    // Superhuman Mail - AASA catch-all, but the root is the inbox and would pull the user out of the draft
        "com.harklabs.hark",            // Hark Pro - AASA path /chat likely opens a new chat (same reason Claude stays unmapped)

        // Checked 2026-10-17: no custom scheme found, and no universal link
        // that opens the app at its root.
        "ai.opencode.mobilecode",       // not on the App Store, nothing to verify
        "app.locallyai.Locally",        // Locally AI - lmstudio.ai AASA lists only a login callback path
        "com.adhoclabs.burner",         // Burner - AASA covers /buy and /promo only
        "com.apple.mobiletimer",        // Clock - clock-* schemes are undocumented and switch tabs, which could close the label editor
        "com.apple.ReminderKitUI.ReminderCreationViewService", // Reminders "create reminder" sheet hosted in another app
        "com.example.piliplus.MU4RQPHZK2", // PiliPlus sideloaded build - its only scheme bilibili:// is shared
        "com.moxco.bumble",             // Bumble - AASA has no root path
        "com.redpax.speakli",           // KeySpeech - no AASA, no known scheme
        "com.tencent.mqq",              // QQ - qm.qq.com catch-all is also claimed by TIM, so iOS picks between them
        "do.fizzy.app.ios",             // Fizzy - AASA catch-all, but the root is the board and would pull the user out of the card

        // Checked 2026-10-24: no custom scheme found, and no universal link
        // that opens the app at its root.
        "app.spine.Spine",              // Spine audiobook player - spine.merifiles.com serves no AASA
        "com.5n6.LiberaGPT",            // LiberaGPT - liberagpt.com serves no AASA
        "com.alipay.iphoneclient",      // Alipay - render.alipay.com AASA covers redirector paths only (p/s/i/, p/s/ulink/)
        "com.antonnovoselov.VivaDicta.XTMY7H3WVC", // Own app, team-ID-suffixed build
        "com.apple.VoiceMemos",         // Voice Memos - no documented scheme
        "com.byoklab.gitdo",            // not on the App Store, nothing to verify
        "com.duckduckgo.mobile.ios",    // DuckDuckGo - every own scheme is an action (ddgNewSearch, ddgFireButton...), http/https are shared, and the AASA catch-all root is a new search
        "com.google.AIEdgeGallery",     // Google AI Edge Gallery - no known scheme; google-ai-edge/gallery carries no iOS source with this id
        "com.noteful-technologies.noteful", // Noteful - no seller site, no AASA, no known scheme
        "com.slack.slackmdm",           // Slack for EMM - slack.com /app/open is also claimed by the main Slack app, so iOS picks between them
        "com.teacapps.QRbot",           // QRbot - qrbot.net AASA covers the x-callback-url scan/create actions only
        "com.whoop.iphone",             // WHOOP - AASA has no root path; /home would pull the user out of the coach chat or journal

        // Checked 2026-10-31: no custom scheme found, and no universal link
        // that opens the app at its root.
        "apify.privateai.macos.prod",   // Enclave - enclaveai.app serves no AASA, closed source
        "app.atomicchat.com",           // Atomic Chat - AtomicBot-ai/Atomic-Chat holds only the desktop build (chat.atomic.app); atomic.chat AASA does not list this id
        "com.blubox.prod",              // blu box - no seller site, no known scheme
        "com.bookfusion.bookfusion",    // BookFusion - AASA covers /highlights/*/open only
        "com.deewarmarket.ios",         // Deewar - deewarmarket.com serves no AASA
        "com.gluegroups.glue",          // Glue - AASA catch-all, but the root is the inbox and would pull the user out of the thread
        "com.kingdee.MyMoneyPro",       // 随手记Pro (Feidee) - feidee.com serves no AASA, no known scheme
        "com.lucas.goals",              // not on the App Store, nothing to verify
        "com.mocomediallc.fastfriend",  // DrugVokrug - drugvokrug.ru AASA root is shared with com.myfriends.live and com.myfriends.dv, so iOS picks between them
        "com.mwaldman.loci-ai",         // Loci - lociai.app AASA covers /link pairing paths only
        "com.spliiit.spliiit",          // Spliiit - spliiit.com serves no AASA
        "com.starshipBattle.commander", // not on the App Store, nothing to verify
        "de.caseprep.app",              // CasePrep - no seller site, no known scheme
        "dk.simonbs.RunestoneEditor",   // Runestone - app source is closed (only the editor framework is open), runestone.app serves no AASA

        // Checked 2026-11-07: no custom scheme found, and no universal link
        // that opens the app at its root.
        "app.spokenly",                 // Spokenly - spokenly.app serves no AASA, closed source (only the macOS Raycast extension is public)
        "com.bot.doubao",               // Doubao - doubao.com AASA covers /share and /oauth/* only
        "com.kagi.assistant",           // Kagi Assistant - kagi.com AASA lists only com.kagi.maps and com.kagi.search; bmikaili/kagi-assistant-ios is a third-party client (io.mikaili.kagiassistant)
        "com.microsoft.smartglass",     // Xbox - www.xbox.com AASA covers /m/* only; no documented scheme
        "com.milim.relay",              // Hermes Conduit - its only scheme conduit:// (CONDUIT_URL_SCHEME in kaishi00/hermes-conduit project.yml) is also registered by app.cogwheel.conduit, so iOS picks between them
        "com.minimax.code",             // MiniMax Code - no AASA on minimax.io or minimaxi.com, closed source
        "com.remio.client",             // Remio - remio.net AASA covers /pair, /connect and /guest only
        "com.simonyam.VivaDicta-beta",  // third-party build of VivaDicta from the public repo; not a shipping app
        "com.world.clank",              // Clank World - clank.world AASA matches / only with a ?scene= query, plus /@* profiles

        // Checked 2026-11-14: no custom scheme found, and no universal link
        // that opens the app at its root.
        "com.anthropic.aibo",           // Claude Duet - claude.ai AASA lists only /magic-link/aibo, /duet-invite and the code callback for this id
        "com.apple.PassbookUIService",  // Wallet / Apple Pay sheet hosted in another app
        "com.doradogames.conflictnations.ww3", // Supremacy: World War 3 - playsupremacy.com serves no AASA, closed source
        "com.willowvoice.ios",          // Willow - willowvoice.com serves no AASA, closed source
        "local.aay.petal.app",          // not on the App Store, nothing to verify
        "pl.edu.vulcan.hebe.ce",        // eduVULCAN - eduvulcan.pl serves no AASA, no known scheme
        "US.Luxy.Luxy",                 // Luxy - onluxy.com serves no AASA, no known scheme

        // Checked 2026-11-21: no custom scheme found, and no universal link
        // that opens the app at its root.
        "ai.mammouth.application",      // Mammouth - mammouth.ai serves no AASA, closed source
        "com.amazon.agentspaces.mobile", // AgentSpaces Mobile (Amazon) - no seller site, no known scheme
        "com.apple.InCallService",      // Phone / FaceTime call screen
        "com.apple.mobileslideshow.photospicker", // Photos picker sheet hosted in another app
        "com.connectedbits.sf311",      // SF311 - sf311.org serves no AASA, no known scheme
        "com.facebook.MAdMan",          // Meta Ads Manager - facebook.com AASA covers /adsmanager/* paths; the Ads Manager home would pull the user out of the ad they were editing
        "com.goodnotesapp.x",           // Goodnotes - AASA covers /s/*, /deeplink/* and invites only, no root path
        "com.groupme.iphone-app",       // GroupMe - AASA covers /join_*, /contact/* invites only
        "com.moodle.moodlemobile",      // Moodle - moodlemobile:// (moodle.config.json in moodlehq/moodleapp) shows an "invalid site" error when opened bare (urlschemes.ts handleCustomURL)
        "com.strava.stravaride",        // Strava - AASA has no root path; /dashboard would pull the user out of the activity they were editing
        "ffinbank.MyFreedom",           // Freedom SuperApp (Bank Freedom Finance Kazakhstan) - bankffin.kz serves no AASA

        // Checked 2026-11-28: no custom scheme found, and no universal link
        // that opens the app at its root.
        "ai.nousresearch.hermes.mobile", // Hermes (Nous Research) - not on the App Store, no public source, nothing to verify
        "com.beeasy.seller",            // Shopee Seller Center - seller.shopee.* AASA covers /universal-link/*, /uls/*, /dlink/* deep links only
        "com.sesameai.sesame.stable",   // Sesame - sesame.com AASA covers /mobile-app/* deep links (profile, app, call) only; no root path
        "com.sitly.app",                // Sitly - app.sitly.com AASA covers /account, /messages/*, /settings and similar only; no root path
        "com.somosplenti.plenti",       // Plenti - plenti.com.co AASA covers /records/* and /referidos only
        "com.wazzup.mobile",            // Wazzup - wazzup24.com serves no AASA, no known scheme
        "mn.onlime",                    // LIME Mongolia - lime.mn serves no AASA, no known scheme
        "tw.zuvio.IRS",                 // Zuvio - zuvio.com.tw serves no AASA, no known scheme

        // Checked 2026-12-05: no custom scheme found, and no universal link
        // that opens the app at its root.
        "com.final.Solair",             // Solair AI - solairai.app serves no AASA, no public source
        "com.fitbit.FitbitMobile",      // Google Health (Fitbit) - fitbit.com AASA covers /in-app/* deep links only; no root path
        "com.glimsoft.Timelines",       // Timelines - timelines.app AASA is webcredentials only, no known scheme
        "com.gnivts.selfemployed",      // Moy Nalog (Russian self-employed tax) - no AASA, no public source, no known scheme
        "com.shanemattner.paassistant", // PA Assistant - not on the App Store, no public source, nothing to verify
        "com.superlogical.rex",         // Rex by Superlogical - superlogical.com serves no AASA; public source hits are the macOS app only
        "com.tomtom.amigo",             // TomTom Maps & Traffic - tomtom.com serves no AASA for the bundle, no known scheme
        "jp.co.jal.dom",                // Japan Airlines - jal.co.jp serves no AASA, no known scheme

        // Checked 2026-12-12: no custom scheme found, and no universal link
        // that opens the app at its root.
        "ai.manus.agents",              // Cue by Manus - cue.im AASA covers /template/*, /s/*, /g/*, /invite/chat/*, /u/* only; no root path
        "arminproducts.Noema",          // Noema - noemaai.com AASA covers /setup/apply only; no public source, no known scheme
        "by.depesha",                   // Depesha (Belarus) - no seller site, no AASA, no public source
        "cn.codeloverme.AgentPhoto",    // Cuebo - no seller site, no AASA, no public source
        "com.brid.AwesomeNote",         // Awesome Note 2 - App Store notes mention a URL handler but name none; bridworks.com serves no AASA
        "com.hvosty.app",               // Hvosty - not on the App Store, no AASA, no public source
        "com.rememberthemilk.mobilertm", // Remember The Milk - no AASA, no URL scheme (RTM forum idea #22647 still asks for one)
        "com.tiimo.app",                // Tiimo - tiimoapp.com serves no AASA, no public source, no known scheme
        "ru.tele2.selfcare",            // t2 (Tele2 Russia) - t2.ru serves no AASA, no known scheme

        // Checked 2026-12-19: no custom scheme found, and no universal link
        // that opens the app at its root.
        "com.apple.Passwords",          // Passwords (iOS 18+) - no documented scheme, no CFBundleURLTypes found in public sources
        "cz.seznam.email",              // Email.cz (Seznam) - email.cz and email.seznam.cz serve no AASA, seznam.cz AASA lists only the browser
        "de.traderepublic.app",         // Trade Republic - traderepublic.com AASA covers /i/*, /j, /transaction/* and other deep pages only; no root path

        // Checked 2026-12-26: no custom scheme found, and no universal link
        // that opens the app at its root.
        "com.google.Antigravity",       // Google Antigravity - antigravity.google serves no AASA, no public source
        "com.angelakismax.browser",     // Lens browser - lens.maximos.work serves no AASA, no public source
        "com.hutchison3g.sundae",       // SMARTY - smarty.co.uk AASA covers /magiclink* and /dashboard/... flows only; no root path
        "com.milo-mode-inc.task-man-ai-ios.prod", // Roma - roma.app AASA covers /s/*, /i/*, /artifacts/*, /lists/* only; no root path
        "com.qsnotes.ios",              // Quick Sticky Notes Pro - no AASA, no public source
        "de.mediamarkt.app",            // MediaMarkt Deutschland - mediamarkt.de AASA does not list the bundle
        "pl.amistad.treespot.gamaGliwice", // Gliwice GAMA - no seller site, no AASA, no public source
        "com.mariabash.smartdomophone", // not on the App Store, no public source
        "com.splitactivities.app",      // delisted from the App Store, no public source
        "fr.forge.app.essai",           // not on the App Store (test build), no public source
        "fr.forge.app.neuve",           // not on the App Store (test build), no public source
        "org.reactjs.native.prod.AuReactNativeApp", // generic React Native bundle id, not on the App Store

        // Share and compose extensions. The surface the user typed into is torn
        // down on return, and the parent app is not where they were.
        "net.whatsapp.WhatsApp.ShareExtension",
        "ph.telegra.Telegraph.Share",   // Telegram share extension
        "org.whispersystems.signal.shareextension", // Signal share extension
        "com.apple.mobilenotes.SharingExtension", // Notes "Add to Notes" share sheet
        "com.linear.ios.ShareExtension", // Linear share extension
        "com.apple.MobileSMS.MessagesNotificationExtension", // Messages quick reply from a notification banner
        "co.anysphere.sand.share",      // Grok Bot mobile (co.anysphere.sand) share extension
        "io.raindrop.ios.share",        // Raindrop.io share extension
        "com.culturedcode.ThingsiPhone.ShareExtension" // Things 3 share extension
    ]

    /// Host apps whose return URL scheme relaunches them onto a *new* surface
    /// instead of resuming the one the user came from.
    ///
    /// Opening a scheme is a launch, not a resume, so for these apps the
    /// teleport drops the user in a fresh tab, chat or message and the text
    /// they were in the middle of is somewhere they now have to go find.
    /// Swiping back by hand is strictly better here - iOS resumes the app
    /// exactly where it was. Settings -> Advanced -> Return to App decides
    /// whether the list is honored.
    ///
    /// Only apps whose scheme is known to be an *action* (compose, search, new
    /// chat) belong here. A wrong entry costs a user a working teleport, so
    /// anything unproven stays out.
    enum StateLosingHostApps {
        struct Entry {
            let bundleId: String
            /// Shown in the Advanced setting so the skipped apps are not a
            /// mystery to the user.
            let displayName: String
        }

        static let entries: [Entry] = [
            // `x-web-search://` is Safari's *search* action: it opens a new tab
            // focused on the search field. The tab the user was reading is
            // still there, but they are no longer on it.
            Entry(bundleId: "com.apple.mobilesafari", displayName: "Safari"),

            // `claude://` lands on a new chat rather than the conversation the
            // keyboard was typing into.
            Entry(bundleId: "com.anthropic.claude", displayName: "Claude"),

            // `orca://` is the app's only scheme (no universal links), and
            // Expo Router turns any incoming URL into navigation: the bare
            // scheme routes to the home screen, out of the agent chat the user
            // was in. No URL resumes the current screen (stablyai/orca, mobile/).
            Entry(bundleId: "com.stably.orca.mobile", displayName: "Orca")
        ]

        static let bundleIds: Set<String> = Set(entries.map(\.bundleId))

        static let displayNames: [String] = entries.map(\.displayName)

        /// Whether the URL-scheme teleport back to `hostId` should be declined
        /// in favor of the manual return prompt.
        ///
        /// These hosts are recognized - we hold a working scheme for every one
        /// of them - so declining is a deliberate choice, not a miss.
        static func shouldDeclineReturnURL(hostId: String, isSkipEnabled: Bool) -> Bool {
            isSkipEnabled && bundleIds.contains(hostId)
        }
    }

    /// Reports a host app we could not return to, so its URL scheme can be
    /// looked up and added to `returnURL(forHostId:)` later.
    ///
    /// Called from both keyboard handoffs - dictation and text processing.
    /// Apps used only for text actions would otherwise never be reported, and
    /// their users would keep losing the teleport back with nothing to show for
    /// it. This is the only thing the app reports - see `DefaultAnalyticsService`.
    private func trackUnrecognizedHostIfNeeded(_ hostId: String) {
        guard !Self.knownNoSchemeHosts.contains(hostId) else { return }
        DefaultAnalyticsService.live.track(.unrecognizedHostApp(bundleId: hostId))
    }

    /// The URL that sends the user back to `bundleId`, or nil when there is no
    /// known way back.
    ///
    /// Most entries are custom schemes. A few apps register none but do claim a
    /// universal link in their `apple-app-site-association`, which works here
    /// because the host app is installed by definition - it is the app the
    /// keyboard was just typing into. The trade-off is that a user who has told
    /// iOS to open that domain in Safari lands on the web page instead of
    /// getting the manual return prompt.
    ///
    /// Not comprehensive: plenty of apps publish no way back at all. Those are
    /// listed in `knownNoSchemeHosts` so they stop being reported as
    /// unrecognized.
    private func returnURL(forHostId bundleId: String) -> URL? {
        let knownURLs: [String: String] = [
            "com.apple.mobilenotes": "mobilenotes://",
            // NOT `sms://`, `messages://`, `imessage://` or `im://`: with no
            // recipient each of them is the *compose* action and lands on a new
            // blank message. `ichat://` is the one Messages scheme that brings
            // the app back to the conversation the user was typing in, draft
            // intact. Measured on device on iOS 26.5 and iOS 27.0.1.
            "com.apple.MobileSMS": "ichat://",
            "com.apple.mobilemail": "message://",
            "com.apple.mobilesafari": "x-web-search://",
            "com.microsoft.Office.Word": "ms-word://",
            "com.culturedcode.ThingsiPhone": "things://",
            "com.google.Gmail": "googlegmail://",
            "com.facebook.Facebook": "fb://",
            "com.facebook.Messenger": "fb-messenger://",
            "com.atebits.Tweetie2": "twitter://",
            "com.toyopagroup.picaboo": "snapchat://",
            "com.burbn.instagram": "instagram://",
            "net.whatsapp.WhatsApp": "whatsapp-consumer://",
            "net.whatsapp.WhatsAppSMB": "whatsapp://",
            "com.telegram.telegram-ios": "tg://",
            "ph.telegra.Telegraph": "tg://",
            "com.viber": "viber://",
            "com.spotify.client": "spotify://",
            "com.apple.Pages": "pages://",
            "com.apple.Numbers": "numbers://",
            "com.apple.Keynote": "keynote://",
            "com.google.chrome.ios": "googlechrome://",
            "com.microsoft.Office.Outlook": "ms-outlook://",
            "com.getdropbox.Dropbox": "dbapi-1://",
            "com.google.Translate": "googletranslate://",
            "com.linkedin.LinkedIn": "linkedin://",
            "com.openai.chat": "com.openai.chat://",
            "ai.perplexity.app": "perplexity-app://",
            "com.anthropic.claude": "claude://",
            "md.obsidian": "obsidian://",
            "im.monica.app.monica": "monica://",
            "com.mem-labs.mem": "mem://",
            "com.google.OPA": "google://",
            "com.cardify.tinder": "tinder://",
            "com.readdle.smartemail": "readdle-spark://",
            "com.hammerandchisel.discord": "discord://",
            "com.google.GoogleMobile": "googlemobileapp://",
            "org.whispersystems.signal": "sgnl://",
            "co.fluder.mobile.FSNotes-iOS": "fsnotes://",
            "ch.threema.iapp": "threema://",
            "com.burbn.barcelona": "barcelona://",
            "com.briansunter.logseq-dev": "logseq://",
            "com.github.stormbreaker.prod": "github://",
            "ai.x.GrokApp": "grok://",
            "com.appliedphasor.secure-shellfish": "shellfish://",
            "com.crystalnix.ServerAuditor": "termius://",
            "com.microsoft.skype.teams": "msteams://",
            "com.reddit.Reddit": "reddit://",
            "pro.writer": "ia-writer://",
            "com.google.gemini": "gemini-app://",
            "ru.yandex.mobile.translate": "yandextranslate://",

            // Verified against the app's own Info.plist, official docs, or the
            // shipping binary.
            "app.swiftgram.ios": "sg://",            // NOT tg:// - shared with official Telegram
            "com.openminis.app": "minis://",
            "com.tencent.xin": "weixin://",
            "com.spotify.client.L32G8C83V9": "spotify://",  // team-ID-suffixed Spotify build
            "com.apple.reminders": "x-apple-reminderkit://", // NOT x-apple-reminder://, unregistered
            "com.letterboxd.LetterboxdApp": "letterboxd://",
            "eusoft.eudic.ip": "eudic://",
            "com.ex3ndr.happy": "happy://",          // Expo scheme in the app's own app.config.js
            "psyche.kelivo": "kelivo://",
            "com.codality.NotationalFlow": "simplenote://",  // this bundle id is Simplenote
            "com.agiletortoise.Drafts5": "drafts://",
            "com.ubercab.UberClient": "uber://",
            "com.tinyspeck.chatlyio": "slack://open", // this bundle id is Slack
            "com.logseq.logseq": "logseq://",        // official build; own ios Info.plist
            "io.element.elementx": "io.element.elementx://", // NOT matrix://, shared with other Matrix clients
            "ai.openclawfoundation.app": "openclaw://",
            "com.apple.shortcuts": "shortcuts://",   // read from Shortcuts.app
            "com.apple.Maps": "maps://",             // read from Maps.app
            "com.google.Maps": "comgooglemaps://",   // Google's published URL-scheme doc
            // The inline Notes editor shown inside other apps. The note itself
            // lives in Notes, so that is where the user came from.
            "com.apple.mobilenotes.EditorExtension": "mobilenotes://",

            // Corroborated across independent sources but not read from the
            // shipping app, so a miss is possible - it degrades to the prompt.
            "notion.id": "notion://",
            "com.meituan.imeituan": "imeituan://",
            "com.newin.nplayer.basic": "nplayer-http://",
            "com.evernote.iPhone.Evernote": "evernote://",
            "jp.naver.line": "line://",
            "com.google.ios.youtube": "youtube://",
            "com.ebay.iphone": "ebay://",
            "com.google.Docs": "googledocs://",
            "com.taobao.taobao4iphone": "taobao://",
            "company.thebrowser.ArcMobile2": "arcmobile2://",
            "com.linear.ios": "linear://",
            "com.iwilab.KakaoTalk": "kakaotalk://",
            "com.apple.AppStore": "itms-apps://",
            "com.xingin.discover": "xhsdiscover://",   // rednote / Xiaohongshu
            "doordash.DoorDashConsumer": "doordash://",
            "pinterest": "pinterest://",

            // Single-source or inferred from a sibling platform. Weaker still,
            // and kept only because a miss costs nothing beyond the prompt the
            // user would otherwise have gotten anyway.
            "com.alibaba.sourcing": "enalibaba://",  // one scheme database, no vendor doc
            "com.automattic.beeper": "beeper://",    // documented for Beeper Desktop, assumed shared
            "com.xiaojukeji.didi": "diditaxi://",    // long-cited legacy scheme, no primary source
            // VK Messenger. NOT https://vk.me/ - the main VK client claims that
            // domain with the same wildcard, so iOS picks between them.
            "com.vk.vkme": "vkme://",

            // No custom scheme; universal link confirmed in the app's AASA file.
            "com.google.ios.ytcreator": "https://studio.youtube.com/",
            "com.amazon.AmazonDE": "https://www.amazon.de/",
            "ru.ivi": "https://www.ivi.ru/",
            "ru.oneme.app": "https://max.ru/",
            "ru.ozon.OzonStore": "https://www.ozon.ru/",
            "com.amazon.AmazonUK": "https://www.amazon.co.uk/",
            "com.amazon.Amazon": "https://www.amazon.com/",
            "com.ClassDojo": "https://www.classdojo.com/ul/home",
            "com.kouzoh.ios.mercari": "https://jp.mercari.com/",
            "com.ubercab.UberEats": "https://www.ubereats.com/",
            "com.zhiliaoapp.musically": "https://www.tiktok.com/",
            "com.google.NotebookLM": "https://notebooklm.google/app",
            "com.360buy.jdmobile": "https://m.jd.com/",
            "com.waze.iphone": "https://www.waze.com/ul",
            "ru.avito.app": "https://www.avito.ru/",
            "vn.com.vng.zingalo": "https://zalo.me/",

            // 2026-09-27. Schemes read from the app's own source.
            "sh.paseo": "paseo://",                          // packages/app/app.config.js in getpaseo/paseo
            "com.silentcircle.SilentPhone": "silentphone://", // spi3/Info.plist; sip: is shared, not used
            "com.apple.mobilecal": "calshow://",             // read from MobileCal.app
            "ai.pocketpal": "pocketpal://",                  // ios/PocketPal/Info.plist
            "app.cogwheel.conduit": "conduit://",            // Release config in Runner.xcodeproj
            "com.brave.ios.browser": "brave://",             // NOT http/https, which it also claims
            "org.mozilla.ios.Firefox": "firefox://",         // NOT http/https, which it also claims
            "com.mattermost.rn": "mattermost://",            // ios/Mattermost/Info.plist
            "io.raindrop.ios": "raindrop://",                // App/App.plist
            "com.ntoporcov.openclient": "openclient://",     // OpenCodeIOSClient/Generated-Info.plist
            "app.nicegram": "nicegram://",                   // Telegram/BUILD; NOT tg://, shared with Telegram

            // 2026-09-28. Schemes read from the app's own source.
            "com.stably.orca.mobile": "orca://",             // Orca; mobile/app.json in stablyai/orca
            "com.t3tools.t3code": "t3code://",               // T3 Code; apps/mobile/app.config.ts in pingdotgg/t3code
            "h3p.Neon-Vision-Editor": "neonvisioneditor://", // Project/Configuration/Info-iOS.plist in h3pdesign/Neon-Vision-Editor
            "xyz.block.buzz.mobile": "buzz://",              // Buzz (Block); mobile/ios/Runner/Info.plist + Flutter/Release.xcconfig in block/buzz

            // 2026-09-27. No custom scheme; universal link confirmed in the
            // app's AASA file, matching the bundle ID at the root or a
            // catch-all path.
            "com.vk.vkclient": "https://vk.com/feed",        // NOT vk:// - several VK apps on one team
            "com.dazz.hoop": "https://hoop.photo/",
            "com.airbnb.app": "https://www.airbnb.com/",
            "com.kk2.rootshell": "https://rootshell.com/",
            "com.moonshot.kimichat": "https://kimi.com/app/",
            "co.hinge.mobile.ios": "https://hinge.co/app/",
            "com.raycast.ios.release": "https://raycast.com/ios-app-link/", // raycast:// is the macOS scheme
            "com.duolingo.DuolingoMobile": "https://duolingo.com/home",     // bare host: www. serves no AASA
            "com.facebook.stellaapp": "https://www.meta.ai/",                // Meta AI
            "com.yandex.alice-app": "https://alice.yandex.ru/",
            "com.google.Dynamite": "https://chat.google.com/",               // Google Chat
            "com.google.producer": "https://www.flowmusic.app/",             // Google Flow Music; bare host 308s to www.
            "com.beeasy.shopee.my": "https://shopee.com.my/",
            "com.abbyhealth.app": "https://app.abbyhealth.app/",             // AASA served at the root, not /.well-known
            "cz.juicymo.contracts.ios.Alza-01": "https://www.alza.cz/",      // Alza
            "com.google.Drive": "https://drive.google.com/drive/my-drive",   // 2026-09-28; AASA path */drive/*my-drive

            // 2026-10-03. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.standardnotes.standardnotes": "com.standardnotes.standardnotes://", // packages/mobile/ios/StandardNotes/Info.plist: the scheme is $(PRODUCT_BUNDLE_IDENTIFIER)
            "com.microsoft.officemobile": "https://m365.cloud.microsoft/",   // Microsoft 365 Copilot; AASA paths / and /*
            "com.skout.SKOUT": "https://www.skout.com/",
            "com.thecarousell.Carousell": "https://www.carousell.sg/",       // carousell.com sits behind a Cloudflare challenge
            "com.apple.supportapp": "https://getsupport.apple.com/",         // Apple Support; AASA catch-all /*

            // 2026-10-10. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "app.getbb.mobile": "bb://",                                     // bb; apps/mobile/app.json in get-bb/bb (Expo "scheme"); not on the App Store, TestFlight build

            // 2026-10-17. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.alibaba.iAliexpress": "https://www.aliexpress.com/",        // AliExpress; AASA served at the root, not /.well-known
            "com.cherryai.cherrystudio-app": "cherrystudio://",              // Cherry Studio; app.config.ts in CherryHQ/cherry-studio-app (Expo "scheme")
            "com.luma.mobile": "https://luma.com/",                          // Luma; AASA /* with exclusions that spare the root
            "com.pentlandFirth.Unwatched": "unwatched://",                   // Unwatched; Unwatched/Info.plist in fer0n/Unwatched
            "dev.bybee.heeler": "heeler://",                                 // Heeler for herdr; Sources/Heeler/Info.plist in ZingerLittleBee/Heeler
            "kz.slando": "https://www.olx.kz/",                              // OLX.kz; AASA paths ["*"]
            "RU.WILDBERRIES.MOBILEAPP": "https://www.wildberries.ru/",       // Wildberries; AASA lists / for the bundle
            "xyz.nextalone.nagram": "nagram://",                             // Nagram; Telegram/Telegram-iOS/Info.plist in NextAlone/Nagram-iOS; NOT tg://, shared with Telegram

            // 2026-10-24. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.comuto.comuto": "https://www.blablacar.fr/",                // BlaBlaCar; AASA lists / for the bundle (www.blablacar.com serves none)
            "com.walmart.electronics": "https://www.walmart.com/",           // Walmart; AASA component /
            "fr.leboncoin.Leboncoin": "https://www.leboncoin.fr/",           // leboncoin; AASA path /
            "im.vector.app": "element://",                                   // Element Classic; Config/AppIdentifiers.xcconfig APPLICATION_SCHEME in element-hq/element-ios; NOT matrix://, shared with other Matrix clients

            // 2026-10-31. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.ebaykleinanzeigen.ebc": "https://www.kleinanzeigen.de/",    // Kleinanzeigen; AASA path / for the bundle
            "com.ss.iphone.ugc.Aweme": "https://www.douyin.com/",            // Douyin; AASA path / for the bundle
            "dev.herdr.HerdrChat": "herdrchat://",                           // HerdrChat; app.json in cobanov/herdrchat (Expo "scheme")
            "ru.yandex.ytaxi": "https://go.yandex/",                         // Yandex Go; AASA path / for the bundle
            "wiki.qaq.flow": "flowdown://",                                  // FlowDown; FlowDown/Resources/InfoPlist/Info-iOS.plist + Configuration/Base.xcconfig in Lakr233/FlowDown

            // 2026-11-07. Scheme read from the app's own source.
            "aoagents.ao": "aomobile://",                                   // Orchestrator.Inc; packages/mobile/app.json in OrchestratorInc/agent-orchestrator (Expo "scheme", first of aomobile / ao-app)
            "ch.protonmail.protonmail": "protonmail://",                    // Proton Mail; project.yml CFBundleURLSchemes in ProtonMail/ios-mail; NOT mailto:, shared

            // 2026-11-14. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.beeasy.shopee.id": "https://shopee.co.id/",                 // Shopee Indonesia; AASA paths * and / for the bundle
            "com.beeasy.shopee.sg": "https://shopee.sg/",                    // Shopee Singapore; AASA paths * and / for the bundle
            "com.goosehouse.echo": "redde://",                               // Hermes Redde; project.yml CFBundleURLSchemes [echo, redde] in goosehouse-llc/redde; NOT echo://, too generic
            "io.robbie.HomeAssistant": "homeassistant://",                   // Home Assistant; Info.plist ${ENV_URL_HANDLER}, set to homeassistant in HomeAssistant.xcodeproj (home-assistant/iOS)
            "pl.znanylekarz": "https://www.znanylekarz.pl/",                 // ZnanyLekarz; AASA /* for the bundle, served at the root, not /.well-known

            // 2026-11-21. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.foyer.thineai.internal": "https://thine.com/redirect",      // Thine AI; AASA path /redirect ("Opens Thine for installed app users") for the bundle
            "com.max.gnclient": "https://gathern.co/",                       // Gathern; AASA path / for the bundle
            "com.openchamber.app": "openchamber://",                         // OpenChamber; packages/mobile/ios/App/App/Info.plist in openchamber/openchamber; not on the App Store
            "org.mozilla.ios.Focus": "firefox-focus://",                     // Firefox Focus; BLOCKZILLA_URL_SCHEME in focus-ios/Blockzilla.xcodeproj (mozilla-mobile/firefox-ios); NOT http/https, which it also claims

            // 2026-11-28. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "cab.snapp.passenger": "https://app.snapp.taxi/",                // Snapp; AASA paths * and / for the bundle
            "com.amazon.AmazonIN": "https://www.amazon.in/",                 // Amazon India; www.amazon.in AASA path / for the bundle
            "com.brave.ios.browser.beta": "brave-beta://",                   // Brave Beta; BRAVE_URL_SCHEME in ios/brave-ios/App/Configuration/Beta.xcconfig (brave/brave-core); NOT http/https, which it also claims
            "com.dreame.smarthome": "https://app.dreame.tech/",              // Dreamehome; AASA path * for the bundle
            "com.wispr.flowapp": "https://wisprflow.ai/",                    // Wispr Flow; AASA path * for the bundle
            "dev.serafim.fast.iphone": "yab://",                             // Yab browser; CFBundleURLSchemes in Phone/project.yml (yetanotherbrowser/yab); NOT http/https, which it also claims

            // 2026-12-05. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.8bit.bitwarden": "bitwarden://",                            // Bitwarden; CFBundleURLSchemes in Bitwarden/Application/Support/Info.plist (bitwarden/ios); NOT otpauth, shared with other authenticators
            "com.emanueledipietro.Remodex": "phodex://",                     // Remodex; CFBundleURLSchemes in CodexMobile/BuildSupport/CodexMobile-Info.plist (Emanuele-web04/remodex)
            "com.facebook.PageAdminApp": "https://business.facebook.com/",   // Meta Business Suite; AASA paths / and * for the bundle
            "com.getinfinitary.app": "infinitary://",                        // Infinitary; CFBundleURLSchemes in ios/Infinitary/Info.plist (infinitary-labs/infinitary-apps)
            "com.google.tasks": "https://tasks.google.com/",                 // Google Tasks; AASA path * for the bundle
            "com.laiwang.DingTalk": "https://h5.dingtalk.com/",              // DingTalk; h5.dingtalk.com AASA path /* for the bundle
            "com.taobao.fleamarket": "https://goofish.com/",                 // Xianyu; goofish.com AASA path * for the bundle, served at the root, not /.well-known
            "ru.rutube.main": "https://rutube.ru/",                          // Rutube; AASA path / for the bundle, served at the root, not /.well-known
            "run.openbot.mobile": "openbot://",                              // OpenBot.run; Expo scheme in apps/mobile/app.json (nightly-labs/openbot)

            // 2026-12-12. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.appflipkart.flipkart": "https://www.flipkart.com/",         // Flipkart; AASA path * for the bundle
            "com.base44.ios": "https://app.base44.com/apps",                 // Base44; AASA /apps for the bundle (staticRoute on one team id, /* on the other)
            "com.booking.BookingApp": "https://www.booking.com/",            // Booking.com; AASA path / for the bundle
            "com.carriez.flutterHbb": "rustdesk://",                         // RustDesk; CFBundleURLSchemes in flutter/ios/Runner/Info.plist, bundle id in Runner.xcodeproj (rustdesk/rustdesk)
            "com.gizmolabs.openwhispr": "openwhispr://",                     // OpenWhispr; Expo scheme in openwhispr-mobile/app.base.json (OpenWhispr/openwhispr)
            "com.google.ios.youtubemusic": "https://music.youtube.com/",     // YouTube Music; AASA path * for the bundle
            "com.google.whisk": "https://labs.google/flowapp",               // Google Flow; labs.google AASA paths /flowapp and /flowapp/* for the bundle
            "com.podzi.callrelay": "https://lineferry.com/",                 // LineFerry; AASA path / for the bundle

            // 2026-12-19. Scheme read from the app's own source, or a universal
            // link confirmed in the app's AASA file at the root or a catch-all path.
            "com.okcupid.app": "https://www.okcupid.com/",                  // OkCupid; AASA path * for the bundle
            "com.ss.iphone.ugc.Ame": "https://www.douyin.com/",              // Douyin; AASA path / for the bundle
            "com.subito.subito": "https://www.subito.it/",                   // Subito.it; AASA path / for the bundle (Apple CDN copy, the origin blocks bots)
            "com.TickTick.task": "https://ticktick.com/webapp",              // TickTick; AASA path /webapp* for the bundle
            "com.todoist.ios": "https://app.todoist.com/app/today",          // Todoist; AASA path /app/?* for the bundle
            "com.uzairansar.hermesmobile": "hermes-agent://",                // Hermex; CFBundleURLSchemes $(HERMES_URL_SCHEME) in HermesMobile/Resources/Info.plist, set in the pbxproj (uzairansaruzi/hermex)
            "com.valvesoftware.Steam": "https://store.steampowered.com/",    // Steam Mobile; AASA path * for the bundle
            "de.dwins.Financeguru": "https://app.finanzguru.de/",            // Finanzguru; AASA path * for the bundle
            "io.practicebetter.mobile": "https://app.practicebetter.io/",    // Practice Better; AASA path * for the bundle
            "me.saffer.sill": "sill://",                                     // Sill; CFBundleURLSchemes in iOSClient/Info.plist (Saffsanity/sill)
            "org.kde.kdeconnect": "kdeconnect://",                           // KDE Connect; CFBundleURLSchemes in KDE Connect/Info.plist (KDE/kdeconnect-ios)
            "ru.yandex.traffic": "https://maps.yandex.ru/",                  // Yandex Maps; AASA paths * and / for the bundle

            // 2026-09-27. Weaker: the AASA lists the bundle ID but only for a
            // specific page, or the scheme comes from vendor docs or community
            // lists rather than the plist. A miss costs nothing beyond the
            // usual prompt.
            "com.quizlet.quizlet": "https://quizlet.com/latest/",
            "com.tongyi.intl": "https://qwen.com/app/",       // Qwen intl; their AASA JSON has a trailing comma
            "com.audible.iphone": "https://www.audible.com/iosinstall/",
            "com.jiangjia.gif": "https://m.ssl.kuaishou.com/app/", // Kuaishou, legacy GIF Kuaishou bundle
            "com.overdesigned.Cheatsheet": "cheatsheet://",   // documented as cheatsheet://add?text=
            "net.ichi2.anki": "anki://",                      // AnkiMobile manual, url-schemes page
            "net.shinyfrog.bear-iOS": "bear://",              // Bear x-callback-url docs
            "app.getmoshi.ios": "moshi://",                   // docs show only moshi://tmux?... forms
            "com.bloomberg.Bloomberg": "https://www.bloomberg.com/latest", // AASA has no root path
            "ru.unlimitedtech.express": "https://xlnk.ms/open/", // eXpress messenger; AASA lists /open/*
            "com.google.Keep": "comgooglekeep://",            // community lists; keep.google.com serves no AASA
            "com.tencent.ww": "wxwork://",                    // WeCom; community lists
            "com.dianping.dpscope": "dianping://",            // community lists; AASA covers /hobbit/ only
            "ru.yandex.mobile.search": "yandexbrowser-open-url://", // Yandex Browser (NOT the Yandex app); an open-URL scheme
            "com.facebook.hatch": "https://muse.ai/open_hatch", // Muse from Meta; 2026-10-03, AASA lists /open_hatch, no root path
            "com.apple.mobileslideshow": "photos-redirect://", // Photos; 2026-10-03, community lists, not read from the binary
            "com.taimi.ios": "https://taimi.com/applink",     // Taimi; 2026-10-10, AASA lists /applink only, no root path
            "com.toggl.daneel": "https://track.toggl.com/timer/", // Toggl Track; 2026-10-10, AASA path /timer/* (the Track web home); toggl.com has no AASA
            "co.switch.Switch": "https://dialpad.com/app/",   // Dialpad (ex-Switch); 2026-10-10, AASA path /app/*
            "com.picsart.studio": "https://picsart.com/open", // Picsart; 2026-10-10, AASA path /open (exact, no trailing slash)
            "com.teslamotors.TeslaApp": "https://www.tesla.com/1/app/home", // Tesla; 2026-10-10, AASA path /1/app/home ("Open Tesla App"), read via Apple's CDN mirror
            "de.barmergek.serviceapp": "https://link-registry.bconnect.barmer.de/barmer/foreground", // Meine BARMER; 2026-10-10, AASA path /barmer/foreground
            "com.microsoft.onenote": "onenote://",            // OneNote; 2026-10-10, vendor docs (Graph "open OneNote client") show only onenote:https://<page> forms
            "com.tapbots.Ivory": "ivory://",                  // Ivory; 2026-10-10, tapbots.com support docs show only ivory://acct/... forms
            "com.bytecrossing.Egern": "egern://",             // Egern; 2026-10-17, vendor docs (egernapp.com/docs/url-scheme)
            "com.kindroid.app": "https://kindroid-ai.firebaseapp.com/", // Kindroid; 2026-10-17, AASA /* on the Firebase auth domain; kindroid.ai serves no AASA
            "com.linguee.DeepLMobileTranslator": "https://www.deepl.com/ul/", // DeepL; 2026-10-17, AASA path /ul/* only, no root path
            "io.elevenlabs.readerapp": "https://elevenlabs.io/readerapp", // ElevenReader; 2026-10-17, AASA lists the exact path /readerapp
            "com.lukilabs.lukiapp": "craftdocs://",           // Craft; 2026-10-24, vendor docs (support.craft.do "Using URL Scheme") show only craftdocs://<action> forms
            "com.fogcreek.trello": "trello://",               // Trello; 2026-10-24, Atlassian support "Automate with URL Scheme" shows only trello://x-callback-url/... forms; AASA has no root path
            "com.kagi.kagiiOS": "orion://",                   // Orion Browser; 2026-10-24, help.kagi.com technical docs show only orion://open-url and orion://search forms
            "org.zulip.Zulip": "zulip://",                    // Zulip; 2026-10-24, ios/Runner/Info.plist in zulip/zulip-flutter, but the app handles only zulip://login, so a bare open just foregrounds it
            "com.asana.Asana": "asana://",                    // Asana; 2026-11-07, community: the shipping IPA's Info.plist quoted on Stack Overflow; app.asana.com AASA lists / but that is Home and would pull the user out of the task
            "com.cisco.squared": "webexteams://",             // Webex; 2026-11-07, help.webex.com "webexteams protocol" article shows only space/meeting forms
            "com.microsoft.msedge": "microsoft-edge://",      // Microsoft Edge; 2026-11-07, community lists (Stack Overflow), no vendor doc for iOS; may open a new tab
            "com.apple.weather": "weather://",                // Weather; 2026-11-14, community (Stack Overflow answer), not read from the binary
            "com.firecore.infuse": "infuse://",               // Infuse; 2026-11-21, vendor docs (support.firecore.com "API for Third-Party Apps") show only infuse://x-callback-url/... forms
            "com.getupnote.ios": "upnote://",                 // UpNote; 2026-11-21, vendor docs (help.getupnote.com x-callback-url endpoints) show only upnote://x-callback-url/... forms; getupnote.com AASA is webcredentials only
            "com.ulyssesapp.mac": "ulysses://",               // Ulysses (universal purchase, this bundle id on iOS too); 2026-11-21, vendor docs (ulysses.app/kb/x-callback-url) show only ulysses://x-callback-url/... forms
            "ru.yandex.mail": "yandexmail://",                // Yandex Mail; 2026-12-05, community: the iOS scheme table of tschoffelen/react-native-email-link (src/ios.js); mail.yandex.ru serves no AASA
            "com.google.photos": "https://photos.google.com/link/gallery", // Google Photos; 2026-12-12, AASA path /link/gallery, no root path
            "com.yahoo.Aerogram": "ymail://",                 // Yahoo Mail; 2026-12-12, community: the iOS scheme table of tschoffelen/react-native-email-link (src/ios.js); mail.yahoo.com AASA covers /mrd/* only
            "fr.free.moncomptefree": "https://www.free.fr/apps/freebox-mon-espace-abonne-mobile-app", // Free (Freebox); 2026-12-19, AASA path /apps/freebox-mon-espace-abonne-mobile-app for the bundle, no root path
            "com.roblox.robloxmobile": "roblox://",           // Roblox; 2026-12-26, vendor docs (create.roblox.com/docs/production/promotion/deeplinks) show only roblox://placeId=... forms; AASA covers /games/* and /share/* only
            "ru.aviasales.app": "https://www.aviasales.ru/my", // Aviasales; 2026-12-26, AASA path /my (the profile tab) for the bundle, no root path
            "com.apple.Translate": "translate://"             // the simulator carries only a stub of Translate.app
        ]

        return knownURLs[bundleId].flatMap(URL.init(string:))
    }
    
    func updateShortcutItems() {
        let needHelpAction = UIApplicationShortcutItem(
            type: QuickActionType.needHelp.rawValue,
            localizedTitle: "Need help?",
            localizedSubtitle: "Open the documentation",
            icon: UIApplicationShortcutIcon(systemImageName: "questionmark.circle"),
            userInfo: [:])
        let searchAction = UIApplicationShortcutItem(
            type: QuickActionType.search.rawValue,
            localizedTitle: "Search",
            localizedSubtitle: "Find notes instantly",
            icon: UIApplicationShortcutIcon(systemImageName: "magnifyingglass"),
            userInfo: [:])
        let askAIAction = UIApplicationShortcutItem(
            type: QuickActionType.askAI.rawValue,
            localizedTitle: "Ask AI",
            localizedSubtitle: "Chat with your notes",
            icon: UIApplicationShortcutIcon(systemImageName: "bubble.left.and.bubble.right.fill"),
            userInfo: [:])
        let recordAction = UIApplicationShortcutItem(
            type: QuickActionType.startRecord.rawValue,
            localizedTitle: "Record",
            localizedSubtitle: "Turn your voice into text",
            icon: UIApplicationShortcutIcon(systemImageName: "microphone.circle.fill"),
            userInfo: [:])

        UIApplication.shared.shortcutItems = [needHelpAction, searchAction, askAIAction, recordAction]
    }
    
    @MainActor
    private func handleTranscriptionActivity(_ userActivity: NSUserActivity) throws {
        logger.logInfo("📱 Handling transcription view activity (Handoff/Siri)")
        
        // Try to get the transcription ID from userInfo
        if let transcriptionIDString = userActivity.userInfo?["id"] as? String,
           let transcriptionID = UUID(uuidString: transcriptionIDString) {
            if let transcription = try dataController.transcription(byId: transcriptionID) {
                router.select(transcription: transcription)
            }
            logger.logInfo("📱 Opening transcription from user activity: \(transcriptionID)")
        } else {
            logger.logError("📱 Failed to get transcription ID from user activity")
        }
    }
}

enum QuickActionType: String {
    case startRecord
    case search
    case askAI
    case needHelp
}
