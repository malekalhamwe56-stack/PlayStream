//
//  ConsoleSwitcherTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleSwitcherSummaryTests {
    @Test func saysHowManyConsolesAreSaved() {
        #expect(ConsoleSwitcherSummary.countLabel(0) == "No consoles saved")
        #expect(ConsoleSwitcherSummary.countLabel(1) == "One console saved")
        #expect(ConsoleSwitcherSummary.countLabel(2) == "Two consoles saved")
        #expect(ConsoleSwitcherSummary.countLabel(5) == "5 consoles saved")
    }
}

struct ConsoleSwitcherSelectionTests {
    private func makeStore() -> ConsoleStore {
        ConsoleStore(fileURL: TestFiles.storeURL())
    }

    @Test func theLastActiveIsTheOneTheDashboardShows() {
        let store = makeStore()
        let livingRoom = store.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        let bedroom = store.add(
            ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77")
        )

        #expect(store.lastActive?.id == bedroom.id)

        store.markActive(id: livingRoom.id)

        #expect(store.lastActive?.id == livingRoom.id)
        #expect(store.profile(withID: livingRoom.id)?.name == "Living room")
    }

    @Test func theChoiceSurvivesTheNextLaunch() {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        let first = store.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))

        store.markActive(id: first.id)

        let reloaded = ConsoleStore(fileURL: url)

        #expect(reloaded.lastActive?.id == first.id)
        #expect(reloaded.lastActive?.name == "Living room")
    }

    @Test func aConsoleThatIsNotSavedCannotBecomeActive() {
        let store = makeStore()
        let saved = store.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )

        store.markActive(id: UUID())

        #expect(store.lastActive?.id == saved.id)
    }

    @Test func removingTheActiveConsoleLeavesAnotherOneActive() {
        let store = makeStore()
        let first = store.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        let second = store.add(
            ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77")
        )
        store.markActive(id: first.id)

        store.remove(id: first.id)

        #expect(store.lastActive?.id == second.id)
    }

    @Test func theDashboardKnowsHowManyConsolesThereAre() {
        let consoles = ConsoleStore(fileURL: TestFiles.storeURL())
        let model = DashboardViewModel(
            consoles: consoles,
            sessions: SessionStore(fileURL: TestFiles.storeURL()),
            probe: StubProbe(result: .reachable(latency: 0.010)),
            streamEngine: UnavailableStreamEngine()
        )

        #expect(model.savedConsoleCount == 0)

        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        #expect(model.savedConsoleCount == 1)
    }
}
