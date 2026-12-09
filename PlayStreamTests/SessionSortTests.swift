//
//  SessionSortTests.swift
//  PlayStreamTests
//

import Foundation
import Testing
@testable import PlayStream

struct SessionSortOrderTests {
    private func makeRecord(
        title: String,
        startedAt: Date,
        duration: TimeInterval
    ) -> SessionRecord {
        SessionRecord(
            consoleName: "Living room",
            title: title,
            startedAt: startedAt,
            duration: duration
        )
    }

    private var records: [SessionRecord] {
        [
            makeRecord(title: "Older long", startedAt: Date(timeIntervalSince1970: 1_000), duration: 90 * 60),
            makeRecord(title: "Newer short", startedAt: Date(timeIntervalSince1970: 3_000), duration: 10 * 60),
            makeRecord(title: "Middle", startedAt: Date(timeIntervalSince1970: 2_000), duration: 40 * 60)
        ]
    }

    @Test func newestFirstPutsTheLatestSessionFirst() {
        let sorted = SessionSortOrder.newestFirst.sorted(records)

        #expect(sorted.map { $0.title } == ["Newer short", "Middle", "Older long"])
    }

    @Test func longestFirstPutsTheLongestSessionFirst() {
        let sorted = SessionSortOrder.longestFirst.sorted(records)

        #expect(sorted.map { $0.title } == ["Older long", "Middle", "Newer short"])
    }

    @Test func sessionsOfTheSameLengthKeepTheNewestFirst() {
        let sameLength = [
            makeRecord(title: "Older", startedAt: Date(timeIntervalSince1970: 1_000), duration: 600),
            makeRecord(title: "Newer", startedAt: Date(timeIntervalSince1970: 2_000), duration: 600)
        ]

        let sorted = SessionSortOrder.longestFirst.sorted(sameLength)

        #expect(sorted.map { $0.title } == ["Newer", "Older"])
    }

    @Test func sortingNeverChangesARecord() {
        let original = records
        let sorted = SessionSortOrder.longestFirst.sorted(original)

        let sortedIDs: Set<UUID> = Set(sorted.map(\.id))
        let originalIDs: Set<UUID> = Set(original.map(\.id))
        let durations: [TimeInterval] = sorted.map(\.duration)
        let expectedDurations: [TimeInterval] = [5_400, 2_400, 600]

        #expect(sorted.count == original.count)
        #expect(sortedIDs == originalIDs)
        #expect(original.map { $0.title } == ["Older long", "Newer short", "Middle"])
        #expect(durations == expectedDurations)
    }

    @Test func anEmptyHistorySortsToNothing() {
        #expect(SessionSortOrder.newestFirst.sorted([]).isEmpty)
        #expect(SessionSortOrder.longestFirst.sorted([]).isEmpty)
    }

    @Test func eachOrderSaysWhatItDoes() {
        #expect(SessionSortOrder.newestFirst.title == "Newest")
        #expect(SessionSortOrder.longestFirst.title == "Longest")
        #expect(SessionSortOrder.newestFirst.explanation.isEmpty == false)
        #expect(SessionSortOrder.longestFirst.explanation.contains("longest"))
    }
}

struct SessionSortStoreTests {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "playstream.sessionSort.\(UUID().uuidString)")!
    }

    @Test func startsOnNewestFirst() {
        let store = SessionSortStore(defaults: makeDefaults())

        #expect(store.order == .newestFirst)
    }

    @Test func keepsTheChoiceForTheNextLaunch() {
        let defaults = makeDefaults()
        let store = SessionSortStore(defaults: defaults)

        store.set(.longestFirst)

        #expect(SessionSortStore(defaults: defaults).order == .longestFirst)
    }

    @Test func anUnknownStoredValueFallsBackToNewestFirst() {
        let defaults = makeDefaults()
        defaults.set("byColour", forKey: "playstream.sessionSortOrder")

        #expect(SessionSortStore(defaults: defaults).order == .newestFirst)
    }
}

struct DashboardKeepsTheNewestFirstTests {
    @Test func theDashboardsThreeRowsStayNewestFirst() async {
        let sessions = SessionStore(fileURL: TestFiles.storeURL())
        let older = SessionRecord(
            consoleName: "Living room",
            title: "Older long",
            startedAt: Date(timeIntervalSince1970: 1_000),
            duration: 90 * 60
        )
        let newer = SessionRecord(
            consoleName: "Living room",
            title: "Newer short",
            startedAt: Date(timeIntervalSince1970: 2_000),
            duration: 10 * 60
        )
        sessions.add(older)
        sessions.add(newer)

        let model = DashboardViewModel(
            consoles: ConsoleStore(fileURL: TestFiles.storeURL()),
            sessions: sessions,
            probe: StubProbe(result: .reachable(latency: 0.01)),
            streamEngine: UnavailableStreamEngine()
        )

        #expect(model.recentSessions.map { $0.title } == ["Newer short", "Older long"])
    }
}
