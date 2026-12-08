//
//  BackupService.swift
//  PlayStream
//

import Foundation

/// Builds the backup file, reads one back, and applies it to this iPhone.
///
/// A restore adds or replaces what the app keeps; nothing here touches the
/// Keychain, so a restored console is not paired until the pairing flow runs
/// again and says so.
final class BackupService {
    let consoles: ConsoleStore
    let sessions: SessionStore
    let quality: StreamQualityStore
    let audio: AudioSettingsStore
    let preferences: AppPreferencesStore
    let controllerSettings: ControllerSettingsStore
    let layouts: VirtualControllerLayoutStore

    init(
        consoles: ConsoleStore,
        sessions: SessionStore,
        quality: StreamQualityStore,
        audio: AudioSettingsStore,
        preferences: AppPreferencesStore,
        controllerSettings: ControllerSettingsStore,
        layouts: VirtualControllerLayoutStore
    ) {
        self.consoles = consoles
        self.sessions = sessions
        self.quality = quality
        self.audio = audio
        self.preferences = preferences
        self.controllerSettings = controllerSettings
        self.layouts = layouts
    }

    // MARK: - What is on this iPhone

    var consoleCount: Int {
        consoles.profiles.count
    }

    var sessionCount: Int {
        sessions.records.count
    }

    /// The settings screens whose values a backup carries.
    var settingsGroupCount: Int {
        5
    }

    // MARK: - Exporting

    func makeBackup(at date: Date = Date()) -> PlayStreamBackup {
        var streamQuality = PlayStreamBackup.StreamQualityBackup()
        streamQuality.global = quality.globalSettings
        streamQuality.consoles = quality.consoleSettings

        return PlayStreamBackup(
            version: PlayStreamBackup.currentVersion,
            exportedAt: date,
            consoles: consoles.profiles,
            sessions: sessions.records,
            streamQuality: streamQuality,
            audio: audio.settings,
            preferences: preferences.preferences,
            controller: controllerSettings.settings,
            virtualLayouts: layouts.layouts
        )
    }

    /// Writes the file into this app's temporary folder and returns it, so the
    /// share sheet can hand it on.
    func exportFile(at date: Date = Date()) throws -> URL {
        let data = try PlayStreamBackup.encode(makeBackup(at: date))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(PlayStreamBackup.fileName(at: date))
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: - Reading

    func plan(from data: Data) throws -> PlayStreamBackup.Plan {
        let backup = try PlayStreamBackup.decode(data)
        return plan(for: backup)
    }

    func plan(for backup: PlayStreamBackup) -> PlayStreamBackup.Plan {
        let existingHosts = Set(consoles.profiles.map { $0.host })
        let consolesToAdd = backup.consoles.filter { !existingHosts.contains($0.host) }
        let existingSessionIDs = Set(sessions.records.map { $0.id })
        let sessionsToAdd = backup.sessions.filter { !existingSessionIDs.contains($0.id) }
        let alreadySaved = backup.consoles.count - consolesToAdd.count

        return PlayStreamBackup.Plan(
            backup: backup,
            consolesToAdd: consolesToAdd,
            sessionsToAdd: sessionsToAdd,
            consolesAlreadySaved: alreadySaved
        )
    }

    // MARK: - Applying

    /// Adds what the file has and this iPhone does not, and copies the settings.
    /// The consoles already saved here keep their names and their pairing.
    func merge(_ plan: PlayStreamBackup.Plan) {
        for profile in plan.consolesToAdd {
            consoles.add(profile)
        }
        addSessions(plan.sessionsToAdd)
        applySettings(from: plan.backup)
    }

    /// Replaces the consoles and the history with the file's, and copies the
    /// settings. Pairing keys are never touched, so a console brought back this
    /// way has to be paired again.
    func replace(_ plan: PlayStreamBackup.Plan) {
        consoles.removeAll()
        sessions.removeAll()
        for profile in plan.backup.consoles {
            consoles.add(profile)
        }
        addSessions(plan.backup.sessions)
        applySettings(from: plan.backup)
    }

    // MARK: - Internals

    private func addSessions(_ records: [SessionRecord]) {
        // Added oldest first, because the store puts each new record at the top.
        for record in records.reversed() {
            sessions.add(record)
        }
    }

    private func applySettings(from backup: PlayStreamBackup) {
        quality.restore(
            global: backup.streamQuality.global,
            consoles: backup.streamQuality.consoles
        )
        audio.restore(backup.audio)
        preferences.restore(backup.preferences)
        controllerSettings.restore(backup.controller)
        layouts.restore(backup.virtualLayouts)
    }
}
