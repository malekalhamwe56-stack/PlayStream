//
//  RecentSessionsWidgetTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct WidgetRecentSessionsTests {
    private func makeRecord(
        title: String,
        startedAt: Date,
        duration: TimeInterval = 42 * 60
    ) -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: title,
            startedAt: startedAt,
            duration: duration
        )
    }

    @Test func keepsTheNewestThreeInTheHistorysOrder() {
        let now = Date()
        let records = (0..<5).map { index in
            makeRecord(
                title: "Session \(index)",
                startedAt: now.addingTimeInterval(Double(-index * 3600))
            )
        }

        let recent = WidgetRecentSessions.make(from: records)

        #expect(recent.sessions.count == 3)
        #expect(recent.sessions.map { $0.title } == ["Session 0", "Session 1", "Session 2"])
    }

    @Test func anEmptyHistoryCarriesNoSession() {
        let recent = WidgetRecentSessions.make(from: [])

        #expect(recent.sessions.isEmpty)
    }

    @Test func aSessionCarriesItsTitleWhenAndLength() {
        let session = WidgetSessionSnapshot(
            id: UUID(),
            title: "Astro's Playroom",
            consoleName: "Living room",
            startedAt: Date(),
            duration: 42 * 60
        )

        #expect(session.title == "Astro's Playroom")
        #expect(session.whenLabel.hasPrefix("Today "))
        #expect(session.durationLabel == "42 min")
    }

    @Test func theLengthReadsAsHoursOnceItPassesOne() {
        let session = WidgetSessionSnapshot(
            id: UUID(),
            title: "Gran Turismo 7",
            consoleName: "Living room",
            startedAt: Date(),
            duration: 90 * 60
        )

        #expect(session.durationLabel == "1 h 30 min")
    }
}

struct RecentSessionsWidgetSyncTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.sessionswidget.\(UUID().uuidString)")!
    }

    @Test func writesTheHistoryForTheWidget() {
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())
        let sessions = SessionStore(fileURL: TestFiles.storeURL())

        let sync = RecentSessionsWidgetSync(sessions: sessions, widget: widget)

        // The subscription writes the history as it is when it starts.
        #expect(widget.loadSessions()?.sessions.isEmpty == true)

        sessions.add(
            SessionRecord(
                consoleName: "Living room",
                title: "Astro's Playroom",
                startedAt: Date(),
                duration: 42 * 60
            )
        )

        let stored = widget.loadSessions()
        #expect(stored?.sessions.count == 1)
        #expect(stored?.sessions.first?.title == "Astro's Playroom")

        _ = sync
    }

    @Test func aNewSessionsReplacesTheOldestInTheWidget() throws {
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        let sync = RecentSessionsWidgetSync(sessions: sessions, widget: widget)

        for index in 0..<4 {
            sessions.add(
                SessionRecord(
                    consoleName: "Living room",
                    title: "Session \(index)",
                    startedAt: Date().addingTimeInterval(Double(index)),
                    duration: 60
                )
            )
        }

        let stored = try #require(widget.loadSessions())
        #expect(stored.sessions.count == 3)
        #expect(stored.sessions.contains { $0.title == "Session 0" } == false)

        sync.refresh(from: sessions)
        #expect(widget.loadSessions()?.sessions.count == 3)
    }

    @Test func clearingTheHistoryEmptiesTheWidget() {
        let widget = ConsoleStatusWidgetStore(defaults: makeDefaults())
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        let sync = RecentSessionsWidgetSync(sessions: sessions, widget: widget)

        sessions.add(
            SessionRecord(consoleName: "Living room", title: "One", startedAt: Date(), duration: 60)
        )
        sessions.removeAll()

        #expect(widget.loadSessions()?.sessions.isEmpty == true)
        _ = sync
    }
}
