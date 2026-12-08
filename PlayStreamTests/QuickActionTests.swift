//
//  QuickActionTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
import UIKit
@testable import PlayStream

struct QuickActionOfferTests {
    private func makeStores() -> (ConsoleStore, SessionStore) {
        (
            ConsoleStore(fileURL: TestFiles.storeURL()),
            SessionStore(fileURL: TestFiles.storeURL())
        )
    }

    private func makeRecord(title: String = "Astro's Playroom") -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: title,
            startedAt: Date(),
            duration: 42 * 60,
            consoleModel: .playStation5
        )
    }

    @Test func nothingSavedOffersNoAction() {
        let (consoles, sessions) = makeStores()

        #expect(QuickActions.offers(consoles: consoles, sessions: sessions).isEmpty)
    }

    @Test func aConsoleThatIsNotPinnedOffersNoDashboardAction() {
        let (consoles, sessions) = makeStores()
        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        #expect(QuickActions.offers(consoles: consoles, sessions: sessions).isEmpty)
    }

    @Test func thePinnedConsoleComesFirstAndNamesIt() throws {
        let (consoles, sessions) = makeStores()
        let livingRoom = consoles.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        consoles.pin(id: livingRoom.id)
        sessions.add(makeRecord())

        let offers = QuickActions.offers(consoles: consoles, sessions: sessions)

        let first = try #require(offers.first)
        #expect(first.action == .pinnedConsole)
        #expect(first.title == "Console")
        #expect(first.subtitle == "Living room")
    }

    @Test func anEmptyHistoryOffersNeitherHistoryScreen() {
        let (consoles, sessions) = makeStores()
        consoles.add(ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42"))

        let actions = QuickActions.offers(consoles: consoles, sessions: sessions).map { $0.action }

        #expect(actions.contains(.recentSessions) == false)
        #expect(actions.contains(.playTime) == false)
    }

    @Test func aSessionOffersTheHistoryAndThePlayTime() throws {
        let (consoles, sessions) = makeStores()
        sessions.add(makeRecord())

        let offers = QuickActions.offers(consoles: consoles, sessions: sessions)

        #expect(offers.map { $0.action } == [.recentSessions, .playTime])

        let history = try #require(offers.first)
        #expect(history.subtitle == "1 session")

        let playTime = try #require(offers.last)
        #expect(playTime.subtitle == "This month · 42 min")
    }

    @Test func theOffersBecomeShortcutItemsOfTheSameAction() throws {
        let (consoles, sessions) = makeStores()
        let console = consoles.add(
            ConsoleProfile(name: "Living room", model: .playStation5, host: "192.168.1.42")
        )
        consoles.pin(id: console.id)
        sessions.add(makeRecord())

        let offers = QuickActions.offers(consoles: consoles, sessions: sessions)
        let items = QuickActions.items(for: offers)

        #expect(items.count == offers.count)
        #expect(items.map { $0.type } == offers.map { $0.action.rawValue })

        let first = try #require(items.first)
        #expect(first.localizedTitle == "Console")
        #expect(first.localizedSubtitle == "Living room")
        #expect(QuickActions.action(for: first) == .pinnedConsole)
    }

    @Test func anUnknownShortcutItemOpensNothing() {
        let item = UIApplicationShortcutItem(
            type: "com.example.somethingelse",
            localizedTitle: "Elsewhere"
        )

        #expect(QuickActions.action(for: item) == nil)
    }
}

struct QuickActionRouterTests {
    @Test func anActionIsOpenedOnceAndThenForgotten() {
        let router = QuickActionRouter()

        router.send(.playTime)
        #expect(router.pending == .playTime)

        #expect(router.take() == .playTime)
        #expect(router.pending == nil)
        #expect(router.take() == nil)
    }
}
