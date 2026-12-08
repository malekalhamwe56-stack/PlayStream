//
//  ConsolePinTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsolePinTests {
    private func makeStore() -> ConsoleStore {
        ConsoleStore(fileURL: TestFiles.storeURL())
    }

    @Test func nothingIsPinnedAtFirst() {
        let store = makeStore()

        #expect(store.pinnedID == nil)
        #expect(store.pinned == nil)
    }

    @Test func pinningKeepsTheConsoleFirstInTheList() {
        let store = makeStore()
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))

        store.pin(id: first.id)

        #expect(store.pinned?.id == first.id)
        #expect(store.orderedForSwitcher.first?.id == first.id)
    }

    @Test func onlyOneConsoleIsPinnedAtATime() {
        let store = makeStore()
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let second = store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))

        store.pin(id: first.id)
        store.pin(id: second.id)

        #expect(store.pinnedID == second.id)
        #expect(store.orderedForSwitcher.first?.id == second.id)
        #expect(store.orderedForSwitcher.filter { $0.id == first.id }.count == 1)
    }

    @Test func thePinSurvivesTheNextLaunch() {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))
        store.pin(id: first.id)

        let reloaded = ConsoleStore(fileURL: url)

        #expect(reloaded.pinnedID == first.id)
        #expect(reloaded.orderedForSwitcher.first?.name == "Living room")
    }

    @Test func togglingThePinnedConsoleReleasesIt() {
        let store = makeStore()
        let console = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        store.togglePin(id: console.id)
        #expect(store.pinnedID == console.id)

        store.togglePin(id: console.id)
        #expect(store.pinnedID == nil)
    }

    @Test func pinningAConsoleThatIsNotSavedDoesNothing() {
        let store = makeStore()
        let saved = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        store.pin(id: UUID())

        #expect(store.pinnedID == nil)
        #expect(store.orderedForSwitcher.first?.id == saved.id)
    }

    @Test func removingThePinnedConsoleReleasesThePin() {
        let store = makeStore()
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let second = store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))
        store.pin(id: first.id)

        store.remove(id: first.id)

        #expect(store.pinnedID == nil)
        #expect(store.orderedForSwitcher.first?.id == second.id)
    }

    @Test func removingEveryConsoleReleasesThePin() {
        let store = makeStore()
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        store.pin(id: first.id)

        store.removeAll()

        #expect(store.pinnedID == nil)
        #expect(store.profiles.isEmpty)
    }

    @Test func thePinnedConsoleIsAheadOfTheActiveOne() {
        let store = makeStore()
        let first = store.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))
        let second = store.add(ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77"))
        store.markActive(id: first.id)
        store.pin(id: second.id)

        #expect(store.orderedForSwitcher.map { $0.id } == [second.id, first.id])
    }
}

struct PinnedConsoleWidgetTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.pinwidget.\(UUID().uuidString)")!
    }

    /// What the switcher writes when a console is pinned: the console is named
    /// for the widget, with no check claimed.
    @Test func pinningNamesTheConsoleWithoutClaimingACheck() throws {
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())

        widget.save(
            WidgetConsoleStatus(
                consoleName: "Bedroom",
                consoleID: UUID(),
                consoleModel: "PlayStation 4",
                isReachable: false,
                routeLabel: "Local network",
                isRemote: false,
                roundTrip: nil,
                checkedAt: .distantPast
            )
        )

        let stored = try #require(widget.load())
        #expect(stored.consoleName == "Bedroom")
        #expect(stored.roundTripLabel == "Not measured")
        #expect(stored.isStale())
    }
}
