//
//  ConsoleStoreTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleStoreTests {
    @Test func startsEmptyWhenNothingWasSaved() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())

        #expect(store.profiles.isEmpty)
        #expect(store.lastActive == nil)
        #expect(store.profile(withHost: "192.168.1.42") == nil)
    }

    @Test func savesAConsoleAndReloadsIt() {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        let reloaded = ConsoleStore(fileURL: url)

        #expect(reloaded.profiles.count == 1)
        #expect(reloaded.profiles.first?.name == "Living room")
        #expect(reloaded.profiles.first?.model == .playStation5)
        #expect(reloaded.profiles.first?.remotePlayPort == 9295)
        #expect(reloaded.lastActive?.host == "192.168.1.42")
    }

    @Test func keepsOneEntryPerAddress() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())

        store.add(ConsoleProfile(name: "Console", model: .unknown, host: "10.0.0.5"))
        store.add(ConsoleProfile(name: "Living room console", model: .playStation4, host: "10.0.0.5"))

        #expect(store.profiles.count == 1)
        #expect(store.profiles.first?.name == "Living room console")
        #expect(store.profiles.first?.model == .playStation4)
    }

    @Test func renamesAConsole() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())
        let stored = store.add(ConsoleProfile(name: "Console", model: .unknown, host: "10.0.0.5"))

        store.rename(id: stored.id, to: "  Bedroom  ")

        #expect(store.profile(withID: stored.id)?.name == "Bedroom")
    }

    @Test func ignoresAnEmptyRename() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())
        let stored = store.add(ConsoleProfile(name: "Console", model: .unknown, host: "10.0.0.5"))

        store.rename(id: stored.id, to: "   ")

        #expect(store.profile(withID: stored.id)?.name == "Console")
    }

    @Test func removesAConsoleAndItsSavedFile() {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        let stored = store.add(ConsoleProfile(name: "Console", model: .unknown, host: "10.0.0.5"))

        store.remove(id: stored.id)

        #expect(store.profiles.isEmpty)
        #expect(store.lastActive == nil)

        let reloaded = ConsoleStore(fileURL: url)
        #expect(reloaded.profiles.isEmpty)
    }

    @Test func removesEveryConsole() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())
        store.add(ConsoleProfile(name: "One", model: .playStation5, host: "10.0.0.5"))
        store.add(ConsoleProfile(name: "Two", model: .playStation4, host: "10.0.0.6"))

        store.removeAll()

        #expect(store.profiles.isEmpty)
        #expect(store.lastActive == nil)
    }

    @Test func lastConnectedIsEmptyUntilASessionRuns() {
        let store = ConsoleStore(fileURL: TestFiles.storeURL())
        let stored = store.add(ConsoleProfile(name: "Console", model: .playStation5, host: "10.0.0.5"))

        #expect(stored.lastConnectedAt == nil)
        #expect(store.profile(withHost: "10.0.0.5")?.lastConnectedLabel == "No session yet")
    }
}

struct SessionStoreTests {
    @Test func historyIsEmptyUntilASessionIsRecorded() {
        let store = SessionStore(fileURL: TestFiles.storeURL())

        #expect(store.records.isEmpty)
    }

    @Test func recordsAndReloadsASession() {
        let url = TestFiles.storeURL()
        let store = SessionStore(fileURL: url)
        store.add(
            SessionRecord(
                consoleName: "Living room",
                title: "Astro's Playroom",
                startedAt: Date(),
                duration: 42 * 60
            )
        )

        let reloaded = SessionStore(fileURL: url)

        #expect(reloaded.records.count == 1)
        #expect(reloaded.records.first?.title == "Astro's Playroom")
        #expect(reloaded.records.first?.durationLabel == "42 min")
    }
}
