//
//  ConsoleSwitcherReorderTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct ConsoleSwitcherReorderTests {
    private func makeStore() -> ConsoleStore {
        ConsoleStore(fileURL: TestFiles.storeURL())
    }

    private func addThree(to store: ConsoleStore) -> (living: ConsoleProfile, bedroom: ConsoleProfile, office: ConsoleProfile) {
        let living = store.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42", savedAt: Date(timeIntervalSince1970: 1_000))
        )
        let bedroom = store.add(
            ConsoleProfile(name: "Bedroom", model: .playStation4, host: "192.168.1.77", savedAt: Date(timeIntervalSince1970: 2_000))
        )
        let office = store.add(
            ConsoleProfile(name: "Office", model: .playStation5, host: "192.168.1.91", savedAt: Date(timeIntervalSince1970: 3_000))
        )
        return (living, bedroom, office)
    }

    private func names(_ store: ConsoleStore) -> [String] {
        store.orderedForSwitcher.map { $0.name }
    }

    /// The position the switcher shows a console at.
    private func index(of console: ConsoleProfile, in store: ConsoleStore) -> Int {
        store.orderedForSwitcher.firstIndex { $0.id == console.id } ?? 0
    }

    @Test func theOrderStartsWithTheDashboardAndTheNewest() {
        let store = makeStore()
        _ = addThree(to: store)

        #expect(names(store) == ["Office", "Bedroom", "Living room"])
        #expect(store.orderIDs.isEmpty)
    }

    @Test func draggingACardKeepsTheNewOrder() throws {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        let consoles = addThree(to: store)

        store.move(
            fromOffsets: IndexSet(integer: index(of: consoles.living, in: store)),
            toOffset: 0
        )

        #expect(names(store) == ["Living room", "Office", "Bedroom"])
        #expect(
            store.orderIDs == [consoles.living.id, consoles.office.id, consoles.bedroom.id]
        )

        let reloaded = ConsoleStore(fileURL: url)
        #expect(names(reloaded) == ["Living room", "Office", "Bedroom"])
    }

    @Test func thePinnedConsoleStaysFirstWhateverTheDrag() {
        let store = makeStore()
        let consoles = addThree(to: store)
        store.pin(id: consoles.bedroom.id)

        #expect(names(store) == ["Bedroom", "Office", "Living room"])

        store.move(
            fromOffsets: IndexSet(integer: index(of: consoles.office, in: store)),
            toOffset: 0
        )

        #expect(names(store) == ["Bedroom", "Office", "Living room"])
        #expect(store.orderIDs.contains(consoles.bedroom.id) == false)
    }

    @Test func reorderingNeverChangesTheConsoleTheDashboardShows() {
        let store = makeStore()
        let consoles = addThree(to: store)
        store.markActive(id: consoles.living.id)

        store.move(
            fromOffsets: IndexSet(integer: index(of: consoles.office, in: store)),
            toOffset: 0
        )

        #expect(store.lastActive?.id == consoles.living.id)
    }

    @Test func aConsoleSavedLaterComesAfterTheOnesTheOrderNames() {
        let store = makeStore()
        let consoles = addThree(to: store)
        store.move(
            fromOffsets: IndexSet(integer: index(of: consoles.living, in: store)),
            toOffset: 0
        )

        store.add(ConsoleProfile(name: "Studio", model: .playStation5, host: "192.168.1.5"))

        #expect(names(store) == ["Living room", "Office", "Bedroom", "Studio"])
    }

    @Test func aConsoleRemovedLeavesTheOrder() {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        let consoles = addThree(to: store)
        store.move(
            fromOffsets: IndexSet(integer: index(of: consoles.living, in: store)),
            toOffset: 0
        )

        store.remove(id: consoles.office.id)

        #expect(store.orderIDs.contains(consoles.office.id) == false)
        #expect(names(store) == ["Living room", "Bedroom"])

        let reloaded = ConsoleStore(fileURL: url)
        #expect(names(reloaded) == ["Living room", "Bedroom"])
    }

    @Test func aFileFromBeforeTheSwitcherCouldBeReorderedStillReads() throws {
        let url = TestFiles.storeURL()
        let store = ConsoleStore(fileURL: url)
        _ = addThree(to: store)

        #expect(store.orderIDs.isEmpty)

        let reloaded = ConsoleStore(fileURL: url)
        #expect(reloaded.orderIDs.isEmpty)
        #expect(names(reloaded) == ["Office", "Bedroom", "Living room"])
    }
}
