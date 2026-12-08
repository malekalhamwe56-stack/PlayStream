//
//  BackupTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct PlayStreamBackupFileTests {
    private func makeBackup() -> PlayStreamBackup {
        PlayStreamBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            consoles: [
                ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
            ],
            sessions: [
                SessionRecord(
                    consoleName: "Living room",
                    title: "Living room",
                    startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                    duration: 600,
                    resolutionLabel: "1080p",
                    frameRate: 60
                )
            ],
            audio: .default,
            preferences: .default,
            controller: .default
        )
    }

    @Test func aFileReadsBackExactlyAsItWasWritten() throws {
        let backup = makeBackup()

        let decoded = try PlayStreamBackup.decode(PlayStreamBackup.encode(backup))

        #expect(decoded.version == PlayStreamBackup.currentVersion)
        #expect(decoded.consoles.count == 1)
        #expect(decoded.consoles.first?.name == "Living room")
        #expect(decoded.consoles.first?.host == "192.168.1.42")
        #expect(decoded.sessions.count == 1)
        #expect(decoded.sessions.first?.resolutionLabel == "1080p")
    }

    @Test func theFileCarriesNoSecret() throws {
        let data = try PlayStreamBackup.encode(makeBackup())
        let text = try #require(String(data: data, encoding: .utf8)).lowercased()

        #expect(text.contains("registrationkey") == false)
        #expect(text.contains("keychain") == false)
        #expect(text.contains("credential") == false)
        #expect(text.contains("account") == false)
    }

    @Test func somethingElseIsNotABackup() {
        #expect(throws: PlayStreamBackup.BackupError.unreadable) {
            _ = try PlayStreamBackup.decode(Data("<html>not a backup</html>".utf8))
        }
    }

    @Test func aNewerFileSaysSoInsteadOfBeingGuessedAt() throws {
        var backup = makeBackup()
        backup.version = PlayStreamBackup.currentVersion + 1
        let data = try PlayStreamBackup.encode(backup)

        #expect(throws: PlayStreamBackup.BackupError.newerVersion(PlayStreamBackup.currentVersion + 1)) {
            _ = try PlayStreamBackup.decode(data)
        }
    }

    @Test func aHugeFileIsRefused() {
        let data = Data(repeating: 0, count: 6 * 1024 * 1024)

        #expect(throws: PlayStreamBackup.BackupError.tooLarge) {
            _ = try PlayStreamBackup.decode(data)
        }
    }

    @Test func theFileIsNamedForTheDayItWasWritten() {
        let name = PlayStreamBackup.fileName(at: Date(timeIntervalSince1970: 1_700_000_000))

        #expect(name.hasPrefix("PlayStream-"))
        #expect(name.hasSuffix(".json"))
    }
}

struct BackupServiceTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.backup.\(UUID().uuidString)")!
    }

    private func makeService(consoles: ConsoleStore? = nil, sessions: SessionStore? = nil) -> BackupService {
        BackupService(
            consoles: consoles ?? ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: sessions ?? SessionStore(fileURL: TestFiles.storeURL()),
            quality: StreamQualityStore(
                defaults: makeDefaults(),
                recommended: StreamQualityOptions.unavailable.recommended
            ),
            audio: AudioSettingsStore(defaults: makeDefaults()),
            preferences: AppPreferencesStore(defaults: makeDefaults()),
            controllerSettings: ControllerSettingsStore(defaults: makeDefaults()),
            layouts: VirtualControllerLayoutStore(defaults: makeDefaults())
        )
    }

    private func makeBackup(
        consoles: [ConsoleProfile] = [],
        sessions: [SessionRecord] = []
    ) -> PlayStreamBackup {
        PlayStreamBackup(
            consoles: consoles,
            sessions: sessions,
            audio: .default,
            preferences: .default,
            controller: .default
        )
    }

    @Test func countsWhatIsOnThisPhone() {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "One", model: .playStation5, host: "10.0.0.1"))
        consoles.add(ConsoleProfile(name: "Two", model: .playStation4, host: "10.0.0.2"))
        let service = makeService(consoles: consoles)

        #expect(service.consoleCount == 2)
        #expect(service.sessionCount == 0)
        #expect(service.settingsGroupCount == 5)
    }

    @Test func thePlanCountsWhatWouldBeAdded() {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Mine", model: .playStation5, host: "10.0.0.1"))
        let service = makeService(consoles: consoles)

        let backup = makeBackup(
            consoles: [
                ConsoleProfile(name: "Mine", model: .playStation5, host: "10.0.0.1"),
                ConsoleProfile(name: "Theirs", model: .playStation4, host: "10.0.0.2")
            ],
            sessions: [
                SessionRecord(consoleName: "Mine", title: "Mine", startedAt: Date(), duration: 60)
            ]
        )

        let plan = service.plan(for: backup)

        #expect(plan.consolesToAdd.count == 1)
        #expect(plan.consolesToAdd.first?.name == "Theirs")
        #expect(plan.consolesAlreadySaved == 1)
        #expect(plan.sessionsToAdd.count == 1)
        #expect(plan.summary.contains("One console"))
        #expect(plan.summary.contains("One session"))
        #expect(plan.summary.contains("will be added"))
    }

    @Test func mergingKeepsWhatThisPhoneAlreadyHad() {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Mine", model: .playStation5, host: "10.0.0.1"))
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        sessions.add(SessionRecord(consoleName: "Mine", title: "Mine", startedAt: Date(), duration: 60))
        let service = makeService(consoles: consoles, sessions: sessions)

        let backup = makeBackup(
            consoles: [
                ConsoleProfile(name: "Mine", model: .playStation5, host: "10.0.0.1"),
                ConsoleProfile(name: "Theirs", model: .playStation4, host: "10.0.0.2")
            ]
        )

        service.merge(service.plan(for: backup))

        #expect(consoles.profiles.count == 2)
        #expect(consoles.profiles.contains { $0.name == "Mine" })
        #expect(consoles.profiles.contains { $0.name == "Theirs" })
        #expect(sessions.records.count == 1)
    }

    @Test func replacingTakesEverythingFromTheFile() {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Mine", model: .playStation5, host: "10.0.0.1"))
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        sessions.add(SessionRecord(consoleName: "Mine", title: "Mine", startedAt: Date(), duration: 60))
        let service = makeService(consoles: consoles, sessions: sessions)

        let backup = makeBackup(
            consoles: [
                ConsoleProfile(name: "Theirs", model: .playStation4, host: "10.0.0.2")
            ],
            sessions: [
                SessionRecord(consoleName: "Theirs", title: "Theirs", startedAt: Date(), duration: 120)
            ]
        )

        service.replace(service.plan(for: backup))

        #expect(consoles.profiles.count == 1)
        #expect(consoles.profiles.first?.name == "Theirs")
        #expect(consoles.lastActive?.name == "Theirs")
        #expect(sessions.records.count == 1)
        #expect(sessions.records.first?.consoleName == "Theirs")
    }

    @Test func aRestoreTakesTheSettingsFromTheFile() {
        let quality = StreamQualityStore(
            defaults: makeDefaults(),
            recommended: StreamQualityOptions.unavailable.recommended
        )
        let audio = AudioSettingsStore(defaults: makeDefaults())
        let preferences = AppPreferencesStore(defaults: makeDefaults())
        let service = BackupService(
            consoles: ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            quality: quality,
            audio: audio,
            preferences: preferences,
            controllerSettings: ControllerSettingsStore(defaults: makeDefaults()),
            layouts: VirtualControllerLayoutStore(defaults: makeDefaults())
        )

        var backup = makeBackup()
        backup.audio.masterVolume = 0.4
        backup.preferences.hapticsEnabled = false
        backup.streamQuality.global.resolution = .hd720

        service.merge(service.plan(for: backup))

        #expect(quality.settings(for: nil).resolution == .hd720)
        #expect(audio.settings.masterVolume == 0.4)
        #expect(preferences.preferences.hapticsEnabled == false)
    }

    @Test func theExportedFileCanBeReadBack() throws {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "10.0.0.1"))
        let service = makeService(consoles: consoles)

        let url = try service.exportFile()
        defer { try? FileManager.default.removeItem(at: url) }

        let data = try Data(contentsOf: url)
        let plan = try service.plan(from: data)

        #expect(plan.backup.consoles.first?.name == "Living room")
        #expect(plan.consolesToAdd.isEmpty)
    }
}
