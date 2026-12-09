//
//  AppServices.swift
//  PlayStream
//

import Foundation

/// The composition root. Every external service is created once here and handed to
/// view models behind a protocol, so a test can supply a double instead.
struct AppServices {
    let consoles: ConsoleStore
    let sessions: SessionStore
    /// The notes the player wrote about their sessions.
    let sessionNotes: SessionNoteStore
    /// The weekly play-time goal the player set.
    let playTimeGoal: PlayTimeGoalStore
    let sessionSort: SessionSortStore
    let preferences: PreferencesStore
    let discovery: ConsoleDiscovering
    let probe: ConsoleProbing
    /// What a console reports it has open, asked during a check.
    let statusReader: ConsoleStatusProviding
    let pairingEngine: PairingEngineProviding
    let pairing: ConsolePairingService
    let streamEngine: StreamEngineProviding
    let streamQuality: StreamQualityStore
    let audioSettings: AudioSettingsStore
    let appPreferences: AppPreferencesStore
    let appLock: AppLockAuthenticating
    /// The PlayStation Network account the registration handshake needs.
    let psn: PSNAccountService
    /// Wakes a console in standby with the registration it already holds.
    let wake: ConsoleWakeService
    let inputTransport: InputTransport
    let controllerSettings: ControllerSettingsStore
    let virtualLayouts: VirtualControllerLayoutStore
    /// The named layouts the user saved, to put on another console.
    let virtualPresets: VirtualControllerPresetStore
    let controllers: ControllerManager
    let backup: BackupService
    let widgetStatus: ConsoleStatusWidgetStore
    /// The checks this iPhone has run against its consoles.
    let connectionLog: ConnectionLogStore
    /// Keeps the sessions widget in step with the history.
    let recentSessionsWidget: RecentSessionsWidgetSync
    /// Keeps the weekly goal widget in step with this week and the goal.
    let goalWidget: PlayTimeGoalWidgetSync

    static let live: AppServices = {
        // The engine this build was made with. With chiaki-ng linked, streaming,
        // controller input and the wake packet go to it; without it, all of them
        // report that plainly instead of pretending to reach a console. Pairing
        // uses the same engine and the account identifier the PSN sign-in keeps.
        let pairingEngine = StreamEngineFactory.makePairing()
        let inputTransport = StreamEngineFactory.makeInputTransport()
        let controllerSettings = ControllerSettingsStore()
        let virtualLayouts = VirtualControllerLayoutStore()
        let virtualPresets = VirtualControllerPresetStore()
        let audioSettings = AudioSettingsStore()
        let appPreferences = AppPreferencesStore()
        let consoles = ConsoleStore()
        let sessions = SessionStore()
        let playTimeGoal = PlayTimeGoalStore()
        let streamQuality = StreamQualityStore()
        let widgetStatus = ConsoleStatusWidgetStore()
        let probe = ConsoleProbe()

        return AppServices(
            consoles: consoles,
            sessions: sessions,
            sessionNotes: SessionNoteStore(),
            playTimeGoal: playTimeGoal,
            sessionSort: SessionSortStore(),
            preferences: PreferencesStore(),
            discovery: SSDPDiscoveryService(),
            probe: probe,
            statusReader: StreamEngineFactory.makeStatusReader(),
            pairingEngine: pairingEngine,
            pairing: ConsolePairingService(engine: pairingEngine),
            streamEngine: StreamEngineFactory.makeStreaming(),
            streamQuality: streamQuality,
            audioSettings: audioSettings,
            appPreferences: appPreferences,
            appLock: BiometricAppLock(),
            psn: PSNAccountService(),
            wake: ConsoleWakeService(probe: probe),
            inputTransport: inputTransport,
            controllerSettings: controllerSettings,
            virtualLayouts: virtualLayouts,
            virtualPresets: virtualPresets,
            controllers: ControllerManager(
                settingsStore: controllerSettings,
                transport: inputTransport,
                appPreferences: appPreferences
            ),
            backup: BackupService(
                consoles: consoles,
                sessions: sessions,
                quality: streamQuality,
                audio: audioSettings,
                preferences: appPreferences,
                controllerSettings: controllerSettings,
                layouts: virtualLayouts
            ),
            widgetStatus: widgetStatus,
            connectionLog: ConnectionLogStore(),
            recentSessionsWidget: RecentSessionsWidgetSync(sessions: sessions),
            goalWidget: PlayTimeGoalWidgetSync(
                sessions: sessions,
                goal: playTimeGoal,
                consoles: consoles
            )
        )
    }()
}
