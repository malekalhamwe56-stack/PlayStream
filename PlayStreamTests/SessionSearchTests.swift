//
//  SessionSearchTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionSearchTests {
    private func makeRecord(
        title: String,
        consoleName: String = "Living room",
        startedAt: Date = Date(),
        duration: TimeInterval = 60
    ) -> SessionRecord {
        SessionRecord(
            consoleName: consoleName,
            title: title,
            startedAt: startedAt,
            duration: duration
        )
    }

    @Test func findsASessionByItsTitle() {
        let record = makeRecord(title: "Astro's Playroom")

        #expect(SessionSearch.matches(record, query: "astro"))
        #expect(SessionSearch.matches(record, query: "PLAYROOM"))
        #expect(SessionSearch.matches(record, query: "Astro's"))
    }

    @Test func findsASessionByItsConsolesName() {
        let record = makeRecord(title: "Astro's Playroom", consoleName: "Bedroom")

        #expect(SessionSearch.matches(record, query: "bed"))
        #expect(SessionSearch.matches(record, query: "BEDROOM"))
    }

    @Test func aSessionWithNeitherIsNotFound() {
        let record = makeRecord(title: "Astro's Playroom", consoleName: "Bedroom")

        #expect(SessionSearch.matches(record, query: "office") == false)
    }

    @Test func anEmptyQueryKeepsEverything() {
        let records = [
            makeRecord(title: "One"),
            makeRecord(title: "Two")
        ]

        #expect(SessionSearch.filter(records, query: "").count == 2)
        #expect(SessionSearch.filter(records, query: "   ").count == 2)
        #expect(SessionSearch.trimmed("  Astro  ") == "Astro")
    }

    @Test func theSearchKeepsTheOrderItWasGiven() {
        let newer = makeRecord(title: "Newer long", startedAt: Date(timeIntervalSince1970: 2_000), duration: 900)
        let older = makeRecord(title: "Older short", startedAt: Date(timeIntervalSince1970: 1_000), duration: 60)

        let byNewest = SessionSearch.filter(
            SessionSortOrder.newestFirst.sorted([older, newer]),
            query: "e"
        )
        let byLongest = SessionSearch.filter(
            SessionSortOrder.longestFirst.sorted([older, newer]),
            query: "e"
        )

        #expect(byNewest.map { $0.title } == ["Newer long", "Older short"])
        #expect(byLongest.map { $0.title } == ["Newer long", "Older short"])
    }

    @Test func searchingNeverChangesARecord() {
        let record = makeRecord(title: "Astro's Playroom", duration: 42 * 60)
        let records = [record]

        _ = SessionSearch.filter(records, query: "astro")

        #expect(record.title == "Astro's Playroom")
        #expect(record.duration == 42 * 60)
        #expect(records.count == 1)
    }

    @Test func aQueryThatFindsNothingLeavesNoRecord() {
        let records = [
            makeRecord(title: "Astro's Playroom"),
            makeRecord(title: "Gran Turismo 7")
        ]

        #expect(SessionSearch.filter(records, query: "zelda").isEmpty)
    }

    @Test func theDashboardRowsAreNotSearched() async {
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        sessions.add(makeRecord(title: "Astro's Playroom", startedAt: Date(timeIntervalSince1970: 1_000)))
        sessions.add(makeRecord(title: "Gran Turismo 7", startedAt: Date(timeIntervalSince1970: 2_000)))

        let model = DashboardViewModel(
            consoles: ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: sessions,
            probe: StubProbe(result: .reachable(latency: 0.01)),
            streamEngine: UnavailableStreamEngine()
        )

        // The dashboard shows its own three rows, whatever is typed elsewhere.
        #expect(model.recentSessions.count == 2)
        #expect(model.recentSessions.first?.title == "Gran Turismo 7")
    }
}
